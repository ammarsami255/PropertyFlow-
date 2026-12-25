import 'package:flutter/material.dart';

class AppConstants {
  // Collections
  static const String colUsers = 'users';
  static const String colCompanies = 'companies';
  static const String colProjects = 'projects';
  static const String colUnits = 'units';
  static const String colCustomers = 'customers';
  static const String colActivities = 'activities';
  static const String colPhoneRegistry = 'phone_registry';
  static const String colCompanyRegistry = 'company_registry';
  static const String colNotifications = 'notifications';

  // Limits & Validation Caps
  // [SEC-08]: Stay safely under Firestore Security Rules' 20-call uncached
  // get()/exists()/getAfter() limit per atomic WriteBatch/Transaction.
  // Worst-case (even without cross-rule getAfter deduplication on legacy
  // phone_registry backfills): caller (1) + target (1) + 2 x 8 = 18 <= 20.
  static const int maxBulkReassignBatchSize = 8;
  static const int maxNameLength = 120;
  static const int maxEmailLength = 254;
  static const int maxCustomerNotesLength = 2000;
  static const int maxShortNoteLength = 500;
  static const int maxActivitySummaryLength = 500;
  static const int maxActivityMetaValueLength = 200;
  static const int maxActorNameLength = 120;
  static const int maxNotificationTitleLength = 120;
  static const int maxNotificationBodyLength = 400;
  static const double maxCustomerPrice = 1000000000000.0;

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

  // Follow-up Types (purely channel labels; no external launch action)
  static const String followUpCall = 'call';
  static const String followUpWhatsapp = 'whatsapp';
  static const String followUpSiteVisit = 'site_visit';
  static const String followUpMeeting = 'meeting';

  static const List<String> allFollowUpTypes = [
    followUpCall,
    followUpWhatsapp,
    followUpSiteVisit,
    followUpMeeting,
  ];

  static String followUpTypeLabel(String type) {
    switch (type) {
      case followUpCall:
        return 'مكالمة';
      case followUpWhatsapp:
        return 'واتساب';
      case followUpSiteVisit:
        return 'معاينة موقع';
      case followUpMeeting:
        return 'اجتماع';
      default:
        return type;
    }
  }

  static Color followUpTypeColor(String type) {
    switch (type) {
      case followUpCall:
        return Colors.blue;
      case followUpWhatsapp:
        return Colors.green;
      case followUpSiteVisit:
        return Colors.teal;
      case followUpMeeting:
        return Colors.indigo;
      default:
        return Colors.grey;
    }
  }

  static IconData followUpTypeIcon(String type) {
    switch (type) {
      case followUpCall:
        return Icons.phone_in_talk_outlined;
      case followUpWhatsapp:
        return Icons.chat_outlined;
      case followUpSiteVisit:
        return Icons.location_on_outlined;
      case followUpMeeting:
        return Icons.groups_outlined;
      default:
        return Icons.event_outlined;
    }
  }

  // Activity Types
  static const String activityCreated = 'created';
  static const String activityNote = 'note';
  static const String activityCall = 'call';
  static const String activityCallAttempt = 'call_attempt';
  static const String activityWhatsapp = 'whatsapp';
  static const String activityWhatsappAttempt = 'whatsapp_attempt';
  static const String activitySiteVisit = 'site_visit';
  static const String activityMeeting = 'meeting';
  static const String activityStatusChange = 'status_change';
  static const String activityPriceChange = 'price_change';
  static const String activityFollowUpScheduled = 'follow_up_scheduled';
  static const String activityFollowUpCompleted = 'follow_up_completed';
  static const String activityFollowUpCleared = 'follow_up_cleared';
  static const String activityLostReasonUpdated = 'lost_reason_updated';
  static const String activityReassigned = 'reassigned';
  static const String activityCustomerEdited = 'customer_edited';
  static const String activityArchived = 'archived';
  static const String activityRestored = 'restored';

  static const List<String> allActivityTypes = [
    activityCreated,
    activityNote,
    activityCall,
    activityCallAttempt,
    activityWhatsapp,
    activityWhatsappAttempt,
    activitySiteVisit,
    activityMeeting,
    activityStatusChange,
    activityPriceChange,
    activityFollowUpScheduled,
    activityFollowUpCompleted,
    activityFollowUpCleared,
    activityLostReasonUpdated,
    activityReassigned,
    activityCustomerEdited,
    activityArchived,
    activityRestored,
  ];

  static const List<String> manualActivityTypes = [
    activityNote,
    activityCall,
    activityWhatsapp,
    activitySiteVisit,
    activityMeeting,
  ];

  static String activityTypeLabel(String type) {
    switch (type) {
      case activityCreated:
        return 'إضافة عميل';
      case activityNote:
        return 'ملاحظة';
      case activityCall:
        return 'مكالمة';
      case activityCallAttempt:
        return 'محاولة اتصال';
      case activityWhatsapp:
        return 'رسالة واتساب';
      case activityWhatsappAttempt:
        return 'محاولة واتساب';
      case activitySiteVisit:
        return 'معاينة موقع';
      case activityMeeting:
        return 'اجتماع';
      case activityStatusChange:
        return 'تغيير الحالة';
      case activityPriceChange:
        return 'تغيير السعر';
      case activityFollowUpScheduled:
        return 'جدولة متابعة';
      case activityFollowUpCompleted:
        return 'إتمام متابعة';
      case activityFollowUpCleared:
        return 'إلغاء متابعة';
      case activityLostReasonUpdated:
        return 'تحديث سبب الخسارة';
      case activityReassigned:
        return 'نقل عميل';
      case activityCustomerEdited:
        return 'تعديل بيانات العميل';
      case activityArchived:
        return 'أرشفة عميل';
      case activityRestored:
        return 'استرجاع عميل';
      default:
        return type;
    }
  }

  static Color activityTypeColor(String type) {
    switch (type) {
      case activityCreated:
        return Colors.blue;
      case activityNote:
        return Colors.blueGrey;
      case activityCall:
        return Colors.blue;
      case activityCallAttempt:
        return Colors.blueGrey;
      case activityWhatsapp:
        return Colors.green;
      case activityWhatsappAttempt:
        return Colors.teal;
      case activitySiteVisit:
        return Colors.teal;
      case activityMeeting:
        return Colors.indigo;
      case activityStatusChange:
        return Colors.orange;
      case activityPriceChange:
        return Colors.amber.shade800;
      case activityFollowUpScheduled:
        return Colors.purple;
      case activityFollowUpCompleted:
        return Colors.green.shade700;
      case activityFollowUpCleared:
        return Colors.grey;
      case activityLostReasonUpdated:
        return Colors.red;
      case activityReassigned:
        return Colors.deepPurple;
      case activityCustomerEdited:
        return Colors.indigo;
      case activityArchived:
        return Colors.brown;
      case activityRestored:
        return Colors.teal;
      default:
        return Colors.grey;
    }
  }

  static IconData activityTypeIcon(String type) {
    switch (type) {
      case activityCreated:
        return Icons.person_add_outlined;
      case activityNote:
        return Icons.note_alt_outlined;
      case activityCall:
        return Icons.phone_outlined;
      case activityCallAttempt:
        return Icons.phone_missed_outlined;
      case activityWhatsapp:
        return Icons.chat_outlined;
      case activityWhatsappAttempt:
        return Icons.mark_chat_unread_outlined;
      case activitySiteVisit:
        return Icons.location_on_outlined;
      case activityMeeting:
        return Icons.groups_outlined;
      case activityStatusChange:
        return Icons.flag_outlined;
      case activityPriceChange:
        return Icons.payments_outlined;
      case activityFollowUpScheduled:
        return Icons.event_outlined;
      case activityFollowUpCompleted:
        return Icons.event_available_outlined;
      case activityFollowUpCleared:
        return Icons.event_busy_outlined;
      case activityLostReasonUpdated:
        return Icons.heart_broken_outlined;
      case activityReassigned:
        return Icons.swap_horiz;
      case activityCustomerEdited:
        return Icons.edit_note_outlined;
      case activityArchived:
        return Icons.archive_outlined;
      case activityRestored:
        return Icons.unarchive_outlined;
      default:
        return Icons.history;
    }
  }

  // Lead Sources
  static const String leadSourceFacebook = 'facebook';
  static const String leadSourceWhatsapp = 'whatsapp';
  static const String leadSourceAqarmap = 'aqarmap';
  static const String leadSourceReferral = 'referral';
  static const String leadSourceColdCall = 'cold_call';
  static const String leadSourceWebsite = 'website';
  static const String leadSourceWalkIn = 'walk_in';
  static const String leadSourceOther = 'other';

  static const List<String> allLeadSources = [
    leadSourceFacebook,
    leadSourceWhatsapp,
    leadSourceAqarmap,
    leadSourceReferral,
    leadSourceColdCall,
    leadSourceWebsite,
    leadSourceWalkIn,
    leadSourceOther,
  ];

  static String leadSourceLabel(String source) {
    switch (source) {
      case leadSourceFacebook:
        return 'فيسبوك';
      case leadSourceWhatsapp:
        return 'واتساب';
      case leadSourceAqarmap:
        return 'عقار ماب';
      case leadSourceReferral:
        return 'توصية';
      case leadSourceColdCall:
        return 'مكالمة باردة';
      case leadSourceWebsite:
        return 'الموقع الإلكتروني';
      case leadSourceWalkIn:
        return 'زيارة مباشرة';
      case leadSourceOther:
        return 'أخرى';
      default:
        return source;
    }
  }

  static Color leadSourceColor(String source) {
    switch (source) {
      case leadSourceFacebook:
        return const Color(0xFF1877F2);
      case leadSourceWhatsapp:
        return Colors.green;
      case leadSourceAqarmap:
        return Colors.teal;
      case leadSourceReferral:
        return Colors.purple;
      case leadSourceColdCall:
        return Colors.orange;
      case leadSourceWebsite:
        return Colors.indigo;
      case leadSourceWalkIn:
        return Colors.brown;
      case leadSourceOther:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  static IconData leadSourceIcon(String source) {
    switch (source) {
      case leadSourceFacebook:
        return Icons.facebook;
      case leadSourceWhatsapp:
        return Icons.chat_outlined;
      case leadSourceAqarmap:
        return Icons.home_work_outlined;
      case leadSourceReferral:
        return Icons.handshake_outlined;
      case leadSourceColdCall:
        return Icons.ring_volume_outlined;
      case leadSourceWebsite:
        return Icons.language;
      case leadSourceWalkIn:
        return Icons.storefront_outlined;
      case leadSourceOther:
        return Icons.more_horiz;
      default:
        return Icons.label_outline;
    }
  }

  // Lost Reasons
  static const String lostReasonPriceTooHigh = 'price_too_high';
  static const String lostReasonPaymentPlan = 'payment_plan';
  static const String lostReasonLocation = 'location';
  static const String lostReasonNotInterested = 'not_interested';
  static const String lostReasonBoughtCompetitor = 'bought_competitor';
  static const String lostReasonNoAnswer = 'no_answer';
  static const String lostReasonOther = 'other';

  static const List<String> allLostReasons = [
    lostReasonPriceTooHigh,
    lostReasonPaymentPlan,
    lostReasonLocation,
    lostReasonNotInterested,
    lostReasonBoughtCompetitor,
    lostReasonNoAnswer,
    lostReasonOther,
  ];

  static String lostReasonLabel(String reason) {
    switch (reason) {
      case lostReasonPriceTooHigh:
        return 'السعر مرتفع';
      case lostReasonPaymentPlan:
        return 'خطة السداد غير مناسبة';
      case lostReasonLocation:
        return 'الموقع غير مناسب';
      case lostReasonNotInterested:
        return 'غير مهتم';
      case lostReasonBoughtCompetitor:
        return 'اشترى من منافس';
      case lostReasonNoAnswer:
        return 'لا يرد';
      case lostReasonOther:
        return 'أخرى';
      default:
        return reason;
    }
  }

  static Color lostReasonColor(String reason) {
    switch (reason) {
      case lostReasonPriceTooHigh:
        return Colors.red;
      case lostReasonPaymentPlan:
        return Colors.deepOrange;
      case lostReasonLocation:
        return Colors.orange.shade800;
      case lostReasonNotInterested:
        return Colors.grey.shade700;
      case lostReasonBoughtCompetitor:
        return Colors.purple;
      case lostReasonNoAnswer:
        return Colors.blueGrey;
      case lostReasonOther:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  static IconData lostReasonIcon(String reason) {
    switch (reason) {
      case lostReasonPriceTooHigh:
        return Icons.trending_up;
      case lostReasonPaymentPlan:
        return Icons.credit_card_off_outlined;
      case lostReasonLocation:
        return Icons.location_off_outlined;
      case lostReasonNotInterested:
        return Icons.not_interested;
      case lostReasonBoughtCompetitor:
        return Icons.store_mall_directory_outlined;
      case lostReasonNoAnswer:
        return Icons.phone_missed_outlined;
      case lostReasonOther:
        return Icons.help_outline;
      default:
        return Icons.help_outline;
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

  // P1 Arabic Messages
  static const String msgUnknownEmployee = 'موظف غير معروف';
  static const String msgLostReasonRequired = 'من فضلك اختر سبب الخسارة';
  static const String msgInvalidLostReason = 'سبب الخسارة غير صالح';
  static const String msgInvalidLeadSource = 'مصدر العميل غير صالح';
  static const String msgInvalidFollowUpType = 'نوع المتابعة غير صالح';
  static const String msgInvalidFollowUpDate = 'تاريخ المتابعة غير صالح';
  static const String msgInvalidPrice = 'من فضلك أدخل سعراً صحيحاً (صفر أو أكثر)';
  static const String msgInvalidActivityType = 'نوع النشاط غير صالح';
  static const String msgInvalidActivitySummary = 'من فضلك اكتب وصفاً للنشاط';
  static const String msgInvalidTargetSales = 'الموظف المختار غير صالح أو معطل';
  static const String msgSameSalesOwner = 'العميل مسند بالفعل لنفس الموظف';
  static const String msgCustomerNotFound = 'تعذر العثور على بيانات العميل';
  static const String msgLeadReassignedAway = 'تم نقل هذا العميل أو سحب صلاحية الوصول إليه';
  static const String msgInvalidActor = 'تعذر التحقق من هوية المستخدم الحالي';
  static const String msgInvalidStatus = 'حالة العميل غير صالحة';
  static const String msgNoFollowUpScheduled = 'لا توجد متابعة مجدولة لهذا العميل';
  static const String msgTextTooLong = 'النص المدخل أطول من الحد المسموح به';
  static const String msgCannotToggleSelfOrAdmin = 'لا يمكن تعديل حالة هذا الحساب';

  // Feature 2 Arabic Messages (Edit & Archive)
  static const String msgCustomerUpdated = 'تم تحديث بيانات العميل بنجاح';
  static const String msgPhoneUpdated = 'تم تحديث رقم الهاتف بنجاح';
  static const String msgCustomerArchived = 'تمت أرشفة العميل بنجاح';
  static const String msgCustomerRestored = 'تم استرجاع العميل بنجاح';
  static const String msgCustomerAlreadyArchived = 'العميل مؤرشف بالفعل';
  static const String msgCustomerNotArchived = 'العميل نشط بالفعل';
  static const String msgArchivedBanner =
      'هذا العميل مؤرشف — يمكنك استرجاعه في أي وقت';
  static const String msgCannotEditArchived =
      'لا يمكن تعديل بيانات عميل مؤرشف، قم باسترجاعه أولاً';
  static const String msgArchivePermissionDenied =
      'ليست لديك صلاحية لأرشفة أو استرجاع هذا العميل';

  // Feature 4: In-app Notification Types
  static const String notifReassigned = 'reassigned';
  static const String notifFollowUpApproaching = 'follow_up_approaching';
  static const String notifFollowUpOverdue = 'follow_up_overdue';

  static const List<String> allNotificationTypes = [
    notifReassigned,
    notifFollowUpApproaching,
    notifFollowUpOverdue,
  ];

  static String notificationTypeLabel(String type) {
    switch (type) {
      case notifReassigned:
        return 'نقل عميل';
      case notifFollowUpApproaching:
        return 'متابعة قادمة';
      case notifFollowUpOverdue:
        return 'متابعة متأخرة';
      default:
        return type;
    }
  }

  static Color notificationTypeColor(String type) {
    switch (type) {
      case notifReassigned:
        return Colors.deepPurple;
      case notifFollowUpApproaching:
        return Colors.orange.shade800;
      case notifFollowUpOverdue:
        return Colors.red.shade700;
      default:
        return Colors.grey;
    }
  }

  static IconData notificationTypeIcon(String type) {
    switch (type) {
      case notifReassigned:
        return Icons.swap_horiz;
      case notifFollowUpApproaching:
        return Icons.schedule;
      case notifFollowUpOverdue:
        return Icons.warning_amber_rounded;
      default:
        return Icons.notifications_outlined;
    }
  }

  // Feature 4 Arabic Messages (Notifications)
  static const String msgNotificationsTitle = 'الإشعارات';
  static const String msgNoNotifications = 'لا توجد إشعارات حالياً';
  static const String msgNoUnreadNotifications = 'لا توجد إشعارات غير مقروءة';
  static const String msgNoFilteredNotifications =
      'لا توجد إشعارات مطابقة للتصفية';
  static const String msgMarkAllRead = 'تحديد الكل كمقروء';
  static const String msgMarkAsRead = 'تحديد كمقروء';
  static const String msgDismissNotification = 'إخفاء الإشعار';
  static const String msgAllMarkedRead = 'تم تحديد جميع الإشعارات كمقروءة';
  static const String msgNotificationActionFailed =
      'تعذر تحديث الإشعار، حاول مرة أخرى';
  static const String msgReassignNotificationFailed =
      'تم نقل العملاء بنجاح، لكن تعذر إرسال بعض الإشعارات';
}
