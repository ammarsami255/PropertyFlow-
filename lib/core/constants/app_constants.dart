import 'package:flutter/material.dart';

class AppConstants {
  // Collections
  static const String colUsers = 'users';
  static const String colCompanies = 'companies';
  static const String colProjects = 'projects';
  static const String colUnits = 'units';
  static const String colCustomers = 'customers';
  static const String colPhoneRegistry = 'phone_registry';
  static const String colCompanyRegistry = 'company_registry';

  // Currency
  static const String currency = 'ج.م';

  // Customer Statuses
  static const String statusFresh = 'fresh';
  static const String statusContacted = 'contacted';
  static const String statusInterested = 'interested';
  static const String statusFollowUp = 'follow_up';
  static const String statusClosed = 'closed';
  static const String statusLost = 'lost';

  static const List<String> allStatuses = [
    statusFresh,
    statusContacted,
    statusInterested,
    statusFollowUp,
    statusClosed,
    statusLost,
  ];

  static String statusLabel(String status) {
    switch (status) {
      case statusFresh:
        return 'جديد';
      case statusContacted:
        return 'تم التواصل';
      case statusInterested:
        return 'مهتم';
      case statusFollowUp:
        return 'متابعة';
      case statusClosed:
        return 'مكتمل / بيع';
      case statusLost:
        return 'خسارة';
      default:
        return status;
    }
  }

  static Color statusColor(String status) {
    switch (status) {
      case statusFresh:
        return Colors.blue;
      case statusContacted:
        return Colors.orange;
      case statusInterested:
        return Colors.amber.shade800;
      case statusFollowUp:
        return Colors.purple;
      case statusClosed:
        return Colors.green;
      case statusLost:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // Roles
  static const String roleAdmin = 'admin';
  static const String roleSales = 'sales';

  static String roleLabel(String role) {
    switch (role) {
      case roleAdmin:
        return 'مسؤول النظام';
      case roleSales:
        return 'مسؤول مبيعات';
      default:
        return role;
    }
  }

  // UI Error & Status Messages (Arabic)
  static const String msgDuplicateCompany = 'اسم الشركة مسجل بالفعل في المنظومة';
  static const String msgDuplicateSales = 'العميل ده متسجل بالفعل';
  static const String msgDuplicateAdminPrefix = 'العميل ده متسجل بالفعل عند: ';
  static const String msgInvalidLogin = 'البريد الإلكتروني أو كلمة المرور غير صحيحة';
  static const String msgAccountDisabled = 'الحساب متوقف، تواصل مع المسؤول';
  static const String msgGenericError = 'حصل خطأ، حاول تاني';
  static const String msgRequiredField = 'من فضلك املأ البيانات المطلوبة';
  static const String msgInvalidPhone = 'رقم الهاتف غير صالح (يجب إدخال رقم هاتف مصري صحيح مثل 01012345678)';
}
