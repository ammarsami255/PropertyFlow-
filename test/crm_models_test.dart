import 'package:flutter_test/flutter_test.dart';
import 'package:propertflow/core/constants/app_constants.dart';
import 'package:propertflow/features/auth/domain/user_model.dart';
import 'package:propertflow/features/customers/domain/customer_model.dart';
import 'package:propertflow/features/properties/domain/property_models.dart';

void main() {
  group('Role Behavior & Authorization Tests', () {
    test('Admin role permissions', () {
      final admin = AppUser(
        uid: 'admin_1',
        name: 'Admin User',
        email: 'admin@demo.com',
        companyId: 'comp_1',
        role: AppConstants.roleAdmin,
        isActive: true,
        createdAt: DateTime.now(),
      );

      expect(admin.isAdmin, isTrue);
      expect(admin.isSales, isFalse);
      expect(admin.isActive, isTrue);
    });

    test('Sales role permissions', () {
      final sales = AppUser(
        uid: 'sales_1',
        name: 'Sales User',
        email: 'sales1@demo.com',
        companyId: 'comp_1',
        role: AppConstants.roleSales,
        isActive: true,
        createdAt: DateTime.now(),
      );

      expect(sales.isSales, isTrue);
      expect(sales.isAdmin, isFalse);
      expect(sales.isActive, isTrue);
    });

    test('Disabled user behavior', () {
      final disabledUser = AppUser(
        uid: 'sales_disabled',
        name: 'Disabled Sales',
        email: 'disabled@demo.com',
        companyId: 'comp_1',
        role: AppConstants.roleSales,
        isActive: false,
        createdAt: DateTime.now(),
      );

      expect(disabledUser.isActive, isFalse);
      // Status toggle
      final reEnabled = disabledUser.copyWith(isActive: true);
      expect(reEnabled.isActive, isTrue);
    });
  });

  group('Company Isolation & Customer Ownership Tests', () {
    test('Customer model enforces companyId and salesId', () {
      final now = DateTime.now();
      final customer = Customer(
        id: 'cust_1',
        companyId: 'company_alpha',
        name: 'Ahmed Mohamed',
        phone: '01012345678',
        phoneNormalized: '201012345678',
        salesId: 'sales_agent_1',
        status: AppConstants.statusFresh,
        price: 3500000.0,
        createdAt: now,
        updatedAt: now,
      );

      expect(customer.companyId, 'company_alpha');
      expect(customer.salesId, 'sales_agent_1');

      final map = customer.toMap();
      expect(map['companyId'], 'company_alpha');
      expect(map['salesId'], 'sales_agent_1');
      expect(map['phoneNormalized'], '201012345678');
      // Verify salesName is NOT stored in customer document (resolved from users/{salesId})
      expect(map.containsKey('salesName'), isFalse);
    });

    test('Project and Unit isolation to company', () {
      const project = Project(
        id: 'proj_1',
        companyId: 'company_alpha',
        name: 'Project 1',
      );
      expect(project.companyId, 'company_alpha');

      const unit = Unit(
        id: 'unit_1',
        companyId: 'company_alpha',
        projectId: 'proj_1',
        projectName: 'Project 1',
        name: 'Unit 101',
        price: 2000000.0,
      );
      expect(unit.companyId, 'company_alpha');
      expect(unit.projectId, 'proj_1');
      expect(unit.price, 2000000.0);
    });
  });
}
