import 'package:flutter/material.dart';
import '../models/../../sections/models/law_metadata.dart';

/// Reusable card displaying an Indian Criminal Law statute on the Home Dashboard.
/// Differentiates visual styles across BNS (navy), BNSS (golden yellow), and BSA (ivory).
class LawCard extends StatelessWidget {
  final LawMetadata law;
  final VoidCallback onTap;

  const LawCard({
    super.key,
    required this.law,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${law.officialTitle}, ${law.statsText}',
      child: Material(
        color: law.cardBackgroundColor,
        borderRadius: BorderRadius.circular(16),
        elevation: 1.5,
        shadowColor: Colors.black.withValues(alpha: 0.1),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('law_card_${law.actCode}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.black.withValues(alpha: 0.05),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Law short and full name
                      Text(
                        '${law.officialTitle.split(',').first} (${law.shortName})',
                        style: TextStyle(
                          color: law.cardTextColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      // Subtitle / Replaced Act info
                      Text(
                        law.subtitle,
                        style: TextStyle(
                          color: law.cardSubtextColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Chapter & Section count badge/text
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: law.cardTextColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          law.statsText,
                          style: TextStyle(
                            color: law.cardTextColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Forward navigation indicator pill
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: law.cardArrowBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      color: law.cardArrowColor,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

