import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const String legalSupportEmail = 'supportmpscaisaarthi.com@gmail.com';

class LegalPolicyDocument {
  const LegalPolicyDocument({
    required this.title,
    required this.icon,
    required this.content,
  });

  final String title;
  final IconData icon;
  final String content;
}

const legalPolicyDocuments = <LegalPolicyDocument>[
  LegalPolicyDocument(
    title: 'Privacy Policy',
    icon: Icons.privacy_tip_outlined,
    content: '''Last Updated: December 4, 2026
MPSC AI SAARTHI™ (operated by DARIX TECHNOLOGIES LLP) is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and safeguard your information when you use our website (mpscaisaarthi.com) and web/mobile applications.
1. Information We Collect:
- Personal Information: Name, email address, phone number, and exam preferences provided during registration.
- Usage & Learning Data: Mock test scores, daily study planner progress, weakness tracking analytics, and AI mentor interactions to personalize your learning experience.
- Payment Information: All payments are securely processed through third-party payment gateways (such as Razorpay). We do not store your credit/debit card numbers, UPI PINs, or net banking passwords on our servers.
2. How We Use Your Information:
- To provide access to MPSC courses, Previous Year Questions (PYQs), revision modules, and AI-assisted mentoring.
- To personalize your study plan and track academic performance.
- To process transactions, send payment confirmations, and provide customer support.
- To improve platform security, performance, and educational content.
3. Data Sharing & Security: We do not sell, rent, or trade your personal data to third parties. Data is shared only with trusted service providers (such as cloud hosting and payment gateways) strictly for operating our services, or when required by Indian law. We use industry-standard encryption and secure authentication to protect your account.
4. Cookies: We use cookies and similar technologies to keep you logged in, remember your preferences, and analyze platform usage.
5. Your Rights, Account Deletion & Contact: You may delete your account directly from the in-app Profile/Settings screen, or request access to, correction of, or deletion of your personal data by emailing us at - supportmpscaisaarthi.com@gmail.com.''',
  ),
  LegalPolicyDocument(
    title: 'Terms & Conditions',
    icon: Icons.description_outlined,
    content: '''Last Updated: December 4, 2026
Welcome to MPSC AI SAARTHI™. These Terms and Conditions govern your use of our website (mpscaisaarthi.com) and educational services operated by DARIX TECHNOLOGIES LLP. By accessing or purchasing from our platform, you agree to these terms.
1. Services Offered: MPSC AI SAARTHI provides digital educational services, including online MPSC exam preparation courses, Previous Year Questions (PYQs), mock tests, daily study planners, weakness tracking, and AI-assisted mentoring.
2. User Account & Eligibility: You are responsible for maintaining the confidentiality of your login credentials. Each paid account is strictly for single-user personal use. Account sharing, screen recording, or unauthorized distribution of study material will result in immediate account termination without refund.
3. Payments & Pricing: All course prices are listed in Indian Rupees (INR). Access to paid courses and features is activated upon successful payment confirmation. We reserve the right to update course pricing or features at any time; price changes will not affect already purchased active subscriptions.
4. Intellectual Property: All content on this platform—including the MPSC AI SAARTHI™ brand name, logo, study material, PYQ compilations, AI workflows, software code, and design—is the exclusive intellectual property of DARIX TECHNOLOGIES LLP. Unauthorized copying, resale, or redistribution is strictly prohibited.
5. Disclaimer: MPSC AI SAARTHI is an independent private EdTech platform and is not affiliated with, endorsed by, or connected to the Maharashtra Public Service Commission (MPSC) or any government body. While our AI tools and study material are designed to assist your preparation, we do not guarantee exam selection or specific ranks.
6. Governing Law: These terms are governed by the laws of India. Any disputes shall be subject to the exclusive jurisdiction of the courts in Kolhapur, Maharashtra, India.''',
  ),
  LegalPolicyDocument(
    title: 'Refund & Cancellation Policy',
    icon: Icons.currency_rupee_rounded,
    content: '''Last Updated: December 4, 2026
At MPSC AI SAARTHI™ (operated by DARIX TECHNOLOGIES LLP), we strive to provide high-quality digital learning resources for MPSC aspirants.
1. Cancellation Policy: Since our products are digital educational courses and instant-access online services, orders cannot be cancelled once the payment is completed and course access has been granted.
2. Refund Policy:
- General Rule: All purchases of digital courses, PYQ packages, revision courses, and subscriptions are non-refundable once access is delivered to your account.
- Eligible Refund Cases: A full refund will be issued strictly in the following scenarios:
  a) Duplicate Payment: If you were charged more than once for the same course due to a technical error.
  b) Failed Activation: If the amount was deducted from your bank/UPI account, but the course was not activated within 48 hours and our support team is unable to resolve the issue.
3. How to Request a Refund: For eligible refund requests, email us within 7 days of the transaction at - supportmpscaisaarthi.com@gmail.com with your registered - email/phone number, payment receipt, and Transaction ID.
4. Refund Processing Timeline: Once verified and approved, refunds will be processed within 5–7 business days and credited back directly to your original payment method (UPI, bank account, or card).''',
  ),
  LegalPolicyDocument(
    title: 'Contact Us',
    icon: Icons.support_agent_rounded,
    content: '''For any queries regarding courses, technical support, or billing, please reach out to us:
- Brand Name: MPSC AI SAARTHI™
- Legal Entity: DARIX TECHNOLOGIES LLP
- Registered Address: R.S. No. 438/2, B Ward, Bhosale Plaza Apartment, Mangalwar Peth, Kolhapur, Maharashtra – 416012
- Email: - supportmpscaisaarthi.com@gmail.com
- Phone / WhatsApp: +91 9185004694
- Support Hours: Monday to Saturday, 10:00 AM – 6:00 PM IST''',
  ),
];

class LegalPoliciesScreen extends StatelessWidget {
  const LegalPoliciesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Legal & Policies')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'MPSC AI SAARTHI™ · DARIX TECHNOLOGIES LLP',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          for (final document in legalPolicyDocuments)
            Card(
              child: ListTile(
                leading: Icon(document.icon),
                title: Text(document.title),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LegalPolicyDetailScreen(document: document),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class LegalPolicyDetailScreen extends StatefulWidget {
  const LegalPolicyDetailScreen({super.key, required this.document});

  final LegalPolicyDocument document;

  @override
  State<LegalPolicyDetailScreen> createState() =>
      _LegalPolicyDetailScreenState();
}

class _LegalPolicyDetailScreenState extends State<LegalPolicyDetailScreen> {
  Future<void> _openContact(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the contact app.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the contact app: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isContact = widget.document.title == 'Contact Us';
    return Scaffold(
      appBar: AppBar(title: Text(widget.document.title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            widget.document.title,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 16),
          SelectableText(
            widget.document.content,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  height: 1.55,
                ),
          ),
          if (isContact) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => _openContact(
                Uri(scheme: 'mailto', path: legalSupportEmail),
              ),
              icon: const Icon(Icons.email_outlined),
              label: const Text('Email support'),
            ),
            OutlinedButton.icon(
              onPressed: () => _openContact(Uri(scheme: 'tel', path: '+919185004694')),
              icon: const Icon(Icons.phone_outlined),
              label: const Text('Call / WhatsApp: +91 9185004694'),
            ),
          ],
        ],
      ),
    );
  }
}

class LegalPoliciesEntryLink extends StatelessWidget {
  const LegalPoliciesEntryLink({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const LegalPoliciesScreen(),
        ),
      ),
      icon: const Icon(Icons.policy_outlined, size: 18),
      label: const Text('Privacy · Terms · Refund · Contact'),
    );
  }
}
