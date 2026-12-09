import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/free_pyq_batch_screen.dart';
import 'package:mpsc_combine_ai/services/pyq_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';

class FreePyqBatchHomeCard extends StatelessWidget {
  const FreePyqBatchHomeCard({
    super.key,
    this.repository,
    this.uid,
    this.canAccessPaidContent,
  });

  final PyqRepository? repository;
  final String? uid;
  final Future<bool> Function(String uid)? canAccessPaidContent;

  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('home-free-pyq-batch-card'),
    clipBehavior: Clip.antiAlias,
    elevation: 3,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.8)),
    ),
    child: InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FreePyqBatchScreen(
            repository: repository,
            uid: uid,
            canAccessPaidContent: canAccessPaidContent,
          ),
        ),
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.navy, AppColors.navyLight],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.history_edu_rounded, color: AppColors.gold),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'FREE PRACTICE',
                      style: TextStyle(
                        color: AppColors.gold,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'PYQ बॅच FREE',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Subject-wise · Year-wise\nScore + Answer Key',
                style: TextStyle(color: Colors.white, height: 1.3),
              ),
              const SizedBox(height: 12),
              const Row(
                children: [
                  Text(
                    'Attempt Free',
                    style: TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.gold,
                    size: 18,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
