import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../../core/constants/app_constants.dart';
import '../../auth/domain/user_model.dart';
import '../../properties/domain/property_models.dart';
import '../domain/company_model.dart';

class SeedService {
  final FirebaseFirestore _firestore;

  SeedService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  static const String demoCompanyId = 'demo_company';
  static const String demoCompanyName = 'Demo Real Estate';

  static const String demoAdminEmail = 'admin@demo.com';
  static const String demoAdminPassword = 'Admin123!';

  static const String demoSales1Email = 'sales1@demo.com';
  static const String demoSales1Password = 'Sales123!';

  static const String demoSales2Email = 'sales2@demo.com';
  static const String demoSales2Password = 'Sales123!';

  /// Executes database seeding without disrupting existing active sessions.
  Future<Map<String, dynamic>> seedDemoData() async {
    final results = <String, dynamic>{};
    final now = DateTime.now();

    // 1. Company
    final companyRef = _firestore.collection(AppConstants.colCompanies).doc(demoCompanyId);
    final company = Company(
      id: demoCompanyId,
      name: demoCompanyName,
      createdAt: now,
      isActive: true,
    );
    await companyRef.set(company.toMap());
    results['company'] = demoCompanyName;

    // 2. Auth Users creation via isolated temporary app
    final tempAppName = 'SeedAuthApp_${now.millisecondsSinceEpoch}';
    final tempApp = await Firebase.initializeApp(
      name: tempAppName,
      options: Firebase.app().options,
    );

    try {
      final tempAuth = FirebaseAuth.instanceFor(app: tempApp);

      // Create Admin
      final adminUid = await _createOrGetAuthUser(
        auth: tempAuth,
        email: demoAdminEmail,
        password: demoAdminPassword,
      );
      final adminUser = AppUser(
        uid: adminUid,
        name: 'مدير الشركة',
        email: demoAdminEmail,
        companyId: demoCompanyId,
        role: AppConstants.roleAdmin,
        isActive: true,
        createdAt: now,
      );
      await _firestore.collection(AppConstants.colUsers).doc(adminUid).set(adminUser.toMap());
      results['admin'] = demoAdminEmail;

      // Create Sales 1
      final sales1Uid = await _createOrGetAuthUser(
        auth: tempAuth,
        email: demoSales1Email,
        password: demoSales1Password,
      );
      final sales1User = AppUser(
        uid: sales1Uid,
        name: 'أحمد محمود (مبيعات 1)',
        email: demoSales1Email,
        companyId: demoCompanyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );
      await _firestore.collection(AppConstants.colUsers).doc(sales1Uid).set(sales1User.toMap());
      results['sales1'] = demoSales1Email;

      // Create Sales 2
      final sales2Uid = await _createOrGetAuthUser(
        auth: tempAuth,
        email: demoSales2Email,
        password: demoSales2Password,
      );
      final sales2User = AppUser(
        uid: sales2Uid,
        name: 'سارة علي (مبيعات 2)',
        email: demoSales2Email,
        companyId: demoCompanyId,
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: now,
      );
      await _firestore.collection(AppConstants.colUsers).doc(sales2Uid).set(sales2User.toMap());
      results['sales2'] = demoSales2Email;
    } finally {
      await tempApp.delete();
    }

    // 3. Projects
    final projARef = _firestore.collection(AppConstants.colProjects).doc('proj_compound_a');
    final projA = Project(id: projARef.id, companyId: demoCompanyId, name: 'كمبوند النخيل (Compound A)');
    await projARef.set(projA.toMap());

    final projBRef = _firestore.collection(AppConstants.colProjects).doc('proj_compound_b');
    final projB = Project(id: projBRef.id, companyId: demoCompanyId, name: 'كمبوند الروضة (Compound B)');
    await projBRef.set(projB.toMap());

    // 4. Units
    final unit1Ref = _firestore.collection(AppConstants.colUnits).doc('unit_a_101');
    final unit1 = Unit(
      id: unit1Ref.id,
      companyId: demoCompanyId,
      projectId: projARef.id,
      projectName: projA.name,
      name: 'شقة A-101',
      price: 2500000.0,
    );
    await unit1Ref.set(unit1.toMap());

    final unit2Ref = _firestore.collection(AppConstants.colUnits).doc('unit_a_102');
    final unit2 = Unit(
      id: unit2Ref.id,
      companyId: demoCompanyId,
      projectId: projARef.id,
      projectName: projA.name,
      name: 'شقة A-102',
      price: 3200000.0,
    );
    await unit2Ref.set(unit2.toMap());

    final unit3Ref = _firestore.collection(AppConstants.colUnits).doc('unit_b_201');
    final unit3 = Unit(
      id: unit3Ref.id,
      companyId: demoCompanyId,
      projectId: projBRef.id,
      projectName: projB.name,
      name: 'فيلا B-201',
      price: 4100000.0,
    );
    await unit3Ref.set(unit3.toMap());

    results['projects'] = [projA.name, projB.name];
    results['units'] = [unit1.name, unit2.name, unit3.name];
    return results;
  }

  Future<String> _createOrGetAuthUser({
    required FirebaseAuth auth,
    required String email,
    required String password,
  }) async {
    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return cred.user!.uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        // Sign in to retrieve UID if already created
        final cred = await auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        return cred.user!.uid;
      }
      rethrow;
    }
  }
}
