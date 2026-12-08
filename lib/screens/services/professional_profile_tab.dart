import 'package:flutter/material.dart';

import '../../backend/auth_service.dart';
import '../../backend/marketplace_service.dart';
import '../../backend/services_service.dart';
import '../../widgets/marketplace_widgets.dart';
import '../settings/account_settings.dart';
import 'my_services_page.dart';

/// A professional's own profile: their service listing and packages, then
/// account settings.
class ProfessionalProfileTab extends StatelessWidget {
  const ProfessionalProfileTab({
    super.key,
    required this.account,
    required this.onSignOut,
    this.auth,
    this.marketplace,
    this.services,
  });

  final Account account;
  final VoidCallback onSignOut;
  final AuthService? auth;
  final MarketplaceService? marketplace;
  final ServicesService? services;

  @override
  Widget build(BuildContext context) {
    return PageList(
      maxWidth: 820,
      children: [
        TabHeader(
          title: account.fullName.trim().isEmpty ? 'Profile' : account.fullName,
          subtitle:
              'This is what creators and brands see in Find services. Keep '
              'your packages and availability up to date.',
        ),
        MyServicesEditor(services: services),
        const SizedBox(height: 24),
        AccountSettingsSection(
          auth: auth,
          marketplace: marketplace,
          onSignOut: onSignOut,
          offerServices: false,
        ),
      ],
    );
  }
}
