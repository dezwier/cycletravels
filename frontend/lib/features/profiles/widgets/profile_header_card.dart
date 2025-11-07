import 'package:flutter/material.dart';
import '../../../core/themes/app_theme.dart';

class ProfileHeaderCard extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Color cardColor;
  final Color textColor;
  final Color textSecondaryColor;
  final VoidCallback onEditPressed;
  final String Function(String?) formatDate;

  const ProfileHeaderCard({
    super.key,
    required this.profile,
    required this.cardColor,
    required this.textColor,
    required this.textSecondaryColor,
    required this.onEditPressed,
    required this.formatDate,
  });

  Widget _buildInfoRow(IconData icon, String text, Color textColor) {
    return Row(
      children: [
        Icon(
          icon,
          size: 14,
          color: textColor,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: textColor,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final fullName = profile['full_name'] as String? ?? 
                     profile['user'] as String? ?? 
                     'User';
    final username = profile['user'] as String?;
    final email = profile['email'] as String? ?? 'N/A';
    final bio = profile['bio'] as String?;
    final location = profile['location'] as String?;
    final imageUrl = profile['image_url'] as String?;
    final joinedSince = profile['joined_since'] as String?;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      color: cardColor,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Profile Image
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.darkGreen,
                            width: 2,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 45,
                          backgroundColor: AppTheme.darkGreen.withValues(alpha: 0.1),
                          backgroundImage: imageUrl != null && imageUrl.isNotEmpty
                              ? NetworkImage(imageUrl)
                              : null,
                          child: imageUrl == null || imageUrl.isEmpty
                              ? Icon(
                                  Icons.person,
                                  size: 35,
                                  color: AppTheme.darkGreen,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Name and Info
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            // Username, Email, Joined Since, Location
                            if (username != null && username.isNotEmpty) ...[
                              _buildInfoRow(
                                Icons.person_outline,
                                username,
                                textSecondaryColor,
                              ),
                              const SizedBox(height: 4),
                            ],
                            _buildInfoRow(
                              Icons.email_outlined,
                              email,
                              textSecondaryColor,
                            ),
                            if (joinedSince != null) ...[
                              const SizedBox(height: 4),
                              _buildInfoRow(
                                Icons.calendar_today_outlined,
                                'Joined ${formatDate(joinedSince)}',
                                textSecondaryColor,
                              ),
                            ],
                            if (location != null && location.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              _buildInfoRow(
                                Icons.location_on_outlined,
                                location,
                                textSecondaryColor,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  // Bio below
                  if (bio != null && bio.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.description_outlined,
                              size: 16,
                              color: AppTheme.darkGreen,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              bio,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: textColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Edit button
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: Icon(
                  Icons.edit_rounded,
                  color: AppTheme.darkGreen,
                  size: 20,
                ),
                onPressed: onEditPressed,
                tooltip: 'Edit Profile',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

