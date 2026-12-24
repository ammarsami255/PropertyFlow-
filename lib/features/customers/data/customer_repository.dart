import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/phone_utils.dart';
import '../domain/customer_model.dart';
import '../../auth/data/auth_repository.dart';

class DuplicatePhoneException implements Exception {
  final String message;
  const DuplicatePhoneException(this.message);

  @override
  String toString() => message;
}

class CustomerRepository {
  final FirebaseFirestore _firestore;

  CustomerRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Stream of customers for a specific sales employee.
  /// Enforces companyId and salesId filter matching Firestore security rules.
  Stream<List<Customer>> watchCustomersForSales({
    required String companyId,
    required String salesId,
  }) {
    return _firestore
        .collection(AppConstants.colCustomers)
        .where('companyId', isEqualTo: companyId)
        .where('salesId', isEqualTo: salesId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) => Customer.fromFirestore(doc)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Stream of all customers in a company for Admin view.
  Stream<List<Customer>> watchAllCustomersForAdmin(String companyId) {
    return _firestore
        .collection(AppConstants.colCustomers)
        .where('companyId', isEqualTo: companyId)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) => Customer.fromFirestore(doc)).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Atomic customer creation with duplicate phone protection.
  ///
  /// Prevents race conditions using a Firestore transaction:
  /// 1. Normalizes phone.
  /// 2. Reads `phone_registry/{companyId}_{phoneNormalized}`.
  /// 3. If exists: throws [DuplicatePhoneException] with role-appropriate message.
  /// 4. If does not exist: creates customer and phone_registry entry atomically.
  Future<void> addCustomer({
    required String companyId,
    required String salesId,
    required bool isAdmin,
    required String name,
    required String rawPhone,
    String? email,
    required String status,
    String? projectId,
    String? projectName,
    String? unitId,
    String? unitName,
    required double price,
    String? notes,
  }) async {
    final phoneNormalized = PhoneUtils.normalizeEgyptianPhone(rawPhone);
    if (phoneNormalized == null) {
      throw const FormatException(AppConstants.msgInvalidPhone);
    }

    final registryDocId = '${companyId}_$phoneNormalized';
    final registryRef = _firestore.collection(AppConstants.colPhoneRegistry).doc(registryDocId);
    final customerRef = _firestore.collection(AppConstants.colCustomers).doc();

    String? existingSalesOwnerName;

    await _firestore.runTransaction((transaction) async {
      final registrySnapshot = await transaction.get(registryRef);

      if (registrySnapshot.exists) {
        // Phone is already registered inside this company!
        if (isAdmin) {
          final data = registrySnapshot.data() ?? {};
          final existingSalesId = data['salesId'] as String?;
          if (existingSalesId != null && existingSalesId.isNotEmpty) {
            // Admin will resolve the sales owner outside the transaction or via customer doc
            existingSalesOwnerName = existingSalesId;
          }
        }
        throw const DuplicatePhoneException(AppConstants.msgDuplicateSales);
      }

      final now = DateTime.now();

      // 1. Create phone registry entry
      transaction.set(registryRef, {
        'companyId': companyId,
        'phoneNormalized': phoneNormalized,
        'customerId': customerRef.id,
        'salesId': salesId,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 2. Create customer entry
      final customer = Customer(
        id: customerRef.id,
        companyId: companyId,
        name: name.trim(),
        phone: rawPhone.trim(),
        phoneNormalized: phoneNormalized,
        email: email?.trim(),
        salesId: salesId,
        status: status,
        projectId: projectId,
        projectName: projectName,
        unitId: unitId,
        unitName: unitName,
        price: price,
        notes: notes?.trim(),
        createdAt: now,
        updatedAt: now,
      );

      transaction.set(customerRef, customer.toMap());
    }).catchError((error) async {
      if (error is DuplicatePhoneException) {
        if (isAdmin && existingSalesOwnerName != null) {
          // Resolve sales user name for admin
          final salesName = await resolveSalesName(existingSalesOwnerName!);
          throw DuplicatePhoneException(
            '${AppConstants.msgDuplicateAdminPrefix}${salesName ?? existingSalesOwnerName}',
          );
        }
      }
      throw error;
    });
  }

  /// Updates customer attributes.
  Future<void> updateCustomer(Customer customer) async {
    final updated = customer.copyWith(updatedAt: DateTime.now());
    await _firestore
        .collection(AppConstants.colCustomers)
        .doc(customer.id)
        .update(updated.toMap());
  }

  /// Resolves the human-readable sales name from users/{salesId}.
  Future<String?> resolveSalesName(String salesId) async {
    try {
      final doc = await _firestore.collection(AppConstants.colUsers).doc(salesId).get();
      if (doc.exists) {
        return doc.data()?['name'] as String?;
      }
    } catch (_) {}
    return null;
  }
}

final customerRepositoryProvider = Provider<CustomerRepository>((ref) {
  return CustomerRepository();
});

/// Riverpod stream provider for Sales customers
final salesCustomersProvider = StreamProvider.autoDispose<List<Customer>>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null || !user.isSales) return const Stream.empty();

  final repo = ref.watch(customerRepositoryProvider);
  return repo.watchCustomersForSales(
    companyId: user.companyId,
    salesId: user.uid,
  );
});

/// Riverpod stream provider for Admin all customers
final adminCustomersProvider = StreamProvider.autoDispose<List<Customer>>((ref) {
  final user = ref.watch(currentUserProfileProvider).value;
  if (user == null || !user.isAdmin) return const Stream.empty();

  final repo = ref.watch(customerRepositoryProvider);
  return repo.watchAllCustomersForAdmin(user.companyId);
});
