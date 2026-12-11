import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../providers/compliance_provider.dart';
import '../widgets/status_pill.dart';

/// Compliance Verdict Screen (Backend Source-of-Truth Rule Breakdown)
class ComplianceVerdictScreen extends StatelessWidget {
  const ComplianceVerdictScreen({super.key});

  Color _bannerColor(String overallStatus) {
    switch (overallStatus.toUpperCase()) {
      case 'COMPLIANT':
        return AppTheme.success;
      case 'VIOLATION':
        return AppTheme.error;
      default:
        return AppTheme.warning;
    }
  }

  IconData _bannerIcon(String overallStatus) {
    switch (overallStatus.toUpperCase()) {
      case 'COMPLIANT':
        return Icons.verified_outlined;
      case 'VIOLATION':
        return Icons.gavel_outlined;
      default:
        return Icons.rate_review_outlined;
    }
  }

  String _bannerTitle(String overallStatus) {
    switch (overallStatus.toUpperCase()) {
      case 'COMPLIANT':
        return 'COMPLIANT WITH LEGAL METROLOGY';
      case 'VIOLATION':
        return 'NON-COMPLIANCE VIOLATION DETECTED';
      case 'INSUFFICIENT_DATA':
        return 'INSUFFICIENT DATA — REQUIRES REVIEW';
      case 'SERVICE_UNAVAILABLE':
        return 'OCR / ANALYSIS UNAVAILABLE — MANUAL REVIEW';
      default:
        return 'REQUIRES HUMAN REVIEW';
    }
  }

  @override
  Widget build(BuildContext context) {
    final compliance = Provider.of<ComplianceProvider>(context);
    final record = compliance.currentInspection;

    if (record == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Compliance Verdict')),
        body: const Center(child: Text('No active inspection record')),
      );
    }

    final statusUpper = record.overallStatus.toUpperCase();
    final isPassed = statusUpper == 'COMPLIANT';
    final bannerColor = _bannerColor(statusUpper);
    final failCount = record.violations.where((r) => r.status == 'FAIL' || !r.isPassed).length;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Compliance Verdict'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTheme.marginMain),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Verdict Banner driven by Backend overall_status
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: bannerColor,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                ),
                child: Column(
                  children: [
                    Icon(
                      _bannerIcon(statusUpper),
                      size: 44,
                      color: Colors.white,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _bannerTitle(statusUpper),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isPassed
                          ? 'All evaluated declarations satisfy the Packaged Commodities Rules, 2011.'
                          : (statusUpper == 'VIOLATION'
                              ? '$failCount mandatory declaration rule(s) failed verification.'
                              : 'Backend flagged this scan for manual inspector review.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Human Review / Uncertainty Reasons from Backend
              if (record.requiresHumanReview && record.reviewReasons.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.warningContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    border: Border.all(color: AppTheme.warning.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.info_outline, size: 18, color: AppTheme.warning),
                          SizedBox(width: 8),
                          Text(
                            'HUMAN REVIEW REQUIRED',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.warning,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...record.reviewReasons.map(
                        (reason) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            '• $reason',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Product Info Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(color: AppTheme.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'INSPECTION ID: ${record.id}',
                            style: Theme.of(context).textTheme.labelSmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        StatusPill(
                          label: statusUpper,
                          isCompliant: isPassed,
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Text(
                      record.productName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${record.storeName} • ${record.locationAddress}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Backend Rule Engine Evaluation Breakdown
              Text(
                'LEGAL METROLOGY 2011 RULES EVALUATION',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(height: 8),

              if (record.violations.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    border: Border.all(color: AppTheme.outline),
                  ),
                  child: const Text(
                    'No granular rule breakdown returned yet. Pending backend evaluation.',
                    style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                  ),
                )
              else
                ...record.violations.map(
                  (rule) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildRuleCheckCard(rule),
                  ),
                ),

              const SizedBox(height: 24),

              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: bannerColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: () =>
                    Navigator.pushNamed(context, '/evidence-report'),
                icon: const Icon(Icons.description_outlined,
                    size: 18, color: Colors.white),
                label: const Text('VIEW VERIFICATION REPORTS & ADD REMARKS'),
              ),
              const SizedBox(height: 10),

              OutlinedButton(
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, '/dashboard'),
                child: const Text('RETURN TO DASHBOARD'),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRuleCheckCard(RuleViolation rule) {
    final st = rule.status.toUpperCase();
    final Color color = st == 'PASS'
        ? AppTheme.success
        : (st == 'FAIL' ? AppTheme.error : AppTheme.warning);
    final IconData icon = st == 'PASS'
        ? Icons.check_circle_outline
        : (st == 'FAIL' ? Icons.highlight_off : Icons.help_outline);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(
          color: st == 'PASS'
              ? AppTheme.outline
              : color.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        rule.ruleName.isNotEmpty ? rule.ruleName : rule.ruleCode,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: st == 'FAIL' ? AppTheme.error : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        st,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                if (rule.extractedValue != null && rule.extractedValue!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Extracted: ${rule.extractedValue}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.primary),
                  ),
                ],
                if (rule.description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    rule.description,
                    style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
