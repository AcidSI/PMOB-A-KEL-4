import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'package:find_it/modules/auth_profile/domain/auth_rules.dart';
import 'package:find_it/modules/auth_profile/widgets/auth_components.dart';
import 'package:find_it/modules/reporting/widgets/report_theme.dart';

/// Lembar bawah & dialog yang dibuka dari halaman Profil.

// ======================================================== Ubah profil

/// Hasil lembar "Ubah profil". `whatsapp` kosong berarti dihapus.
typedef ProfileEdit = ({String name, String whatsapp});

Future<ProfileEdit?> showProfileEditSheet(
  BuildContext context, {
  required String initialName,
  required String initialWhatsapp,
}) {
  return showModalBottomSheet<ProfileEdit>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ReportColors.surface,
    builder: (_) => _ProfileEditSheet(
      initialName: initialName,
      initialWhatsapp: initialWhatsapp,
    ),
  );
}

class _ProfileEditSheet extends StatefulWidget {
  const _ProfileEditSheet({
    required this.initialName,
    required this.initialWhatsapp,
  });

  final String initialName;
  final String initialWhatsapp;

  @override
  State<_ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends State<_ProfileEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.initialName);
  late final _whatsappController = TextEditingController(
    text: widget.initialWhatsapp,
  );

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onChanged);
    _whatsappController.addListener(_onChanged);
  }

  void _onChanged() => setState(() {});

  /// Tombol Simpan aktif hanya bila ada yang berubah.
  bool get _isDirty =>
      AuthRules.normalizeName(_nameController.text) !=
          AuthRules.normalizeName(widget.initialName) ||
      (AuthRules.normalizeWhatsapp(_whatsappController.text) ?? '') !=
          (AuthRules.normalizeWhatsapp(widget.initialWhatsapp) ?? '');

  @override
  void dispose() {
    _nameController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (!_isDirty) {
      Navigator.pop(context);
      return;
    }
    Navigator.pop<ProfileEdit>(context, (
      name: AuthRules.normalizeName(_nameController.text),
      whatsapp: _whatsappController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + keyboard),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ubah profil',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Email kampus dan NIM/NIP tidak dapat diubah.',
              style: TextStyle(fontSize: 13, color: ReportColors.muted),
            ),
            const SizedBox(height: 18),
            TextFormField(
              key: const Key('profile-edit-name'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                LengthLimitingTextInputFormatter(AuthRules.maxNameLength),
              ],
              validator: (v) =>
                  AuthRules.validateFullName(v, field: 'Nama lengkap'),
              decoration: reportInputDecoration(
                prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
              ).copyWith(labelText: 'Nama lengkap'),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('profile-edit-whatsapp'),
              controller: _whatsappController,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              inputFormatters: whatsappInputFormatters,
              validator: AuthRules.validateWhatsapp,
              onFieldSubmitted: (_) => _save(),
              decoration:
                  reportInputDecoration(
                    hint: '08xxxxxxxxxx',
                    prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                  ).copyWith(
                    labelText: 'Nomor WhatsApp (opsional)',
                    helperText:
                        'Kosongkan untuk menghapus. Hanya dibagikan setelah '
                        'klaim disetujui kedua pihak.',
                  ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('profile-edit-save'),
              onPressed: _isDirty ? _save : null,
              style: FilledButton.styleFrom(
                backgroundColor: ReportColors.green,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ReportRadius.button),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Simpan perubahan'),
            ),
          ],
        ),
      ),
    );
  }
}

// ========================================================== Foto profil

enum AvatarAction { camera, gallery, remove }

/// Pilihan sumber foto profil. [hasPhoto] menampilkan opsi "Hapus foto".
Future<AvatarAction?> showAvatarOptionsSheet(
  BuildContext context, {
  required bool hasPhoto,
}) {
  return showModalBottomSheet<AvatarAction>(
    context: context,
    showDragHandle: true,
    backgroundColor: ReportColors.surface,
    builder: (sheetContext) {
      Widget option(
        AvatarAction action,
        IconData icon,
        String label, {
        bool danger = false,
      }) {
        final color = danger ? ReportColors.lost : ReportColors.ink;
        return ListTile(
          key: Key('avatar-${action.name}'),
          leading: Icon(icon, color: danger ? ReportColors.lost : ReportColors.green),
          title: Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w600, color: color),
          ),
          onTap: () => Navigator.pop(sheetContext, action),
        );
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  'Foto profil',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Foto dipotong persegi dan metadata lokasinya dihapus.',
                  style: TextStyle(fontSize: 13, color: ReportColors.muted),
                ),
              ),
              option(
                AvatarAction.camera,
                Icons.photo_camera_outlined,
                'Ambil foto',
              ),
              option(
                AvatarAction.gallery,
                Icons.photo_library_outlined,
                'Pilih dari galeri',
              ),
              if (hasPhoto)
                option(
                  AvatarAction.remove,
                  Icons.delete_outline_rounded,
                  'Hapus foto',
                  danger: true,
                ),
            ],
          ),
        ),
      );
    },
  );
}

// ========================================================= Lembar info

/// Satu poin di lembar info.
typedef ProfileInfoPoint = ({IconData icon, String title, String body});

/// Lembar informasi sederhana (Privasi & data, Bantuan & panduan).
Future<void> showProfileInfoSheet(
  BuildContext context, {
  required String title,
  required List<ProfileInfoPoint> points,
  String? footnote,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ReportColors.surface,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      builder: (_, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          for (final point in points) _InfoPoint(point: point),
          if (footnote != null) ...[
            const SizedBox(height: 4),
            Text(
              footnote,
              style: const TextStyle(fontSize: 12, color: ReportColors.muted),
            ),
          ],
        ],
      ),
    ),
  );
}

class _InfoPoint extends StatelessWidget {
  const _InfoPoint({required this.point});
  final ProfileInfoPoint point;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFE1F3E5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(point.icon, size: 18, color: ReportColors.green),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  point.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: ReportColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  point.body,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: ReportColors.body,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ===================================================== Konfirmasi keluar

Future<bool> confirmSignOut(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Keluar dari Find!t?'),
      content: const Text(
        'Draf laporan yang belum dikirim akan dihapus dari perangkat ini. '
        'Profil dan laporanmu tetap tersimpan; kamu bisa masuk lagi kapan '
        'saja.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('profile-logout-confirm'),
          onPressed: () => Navigator.pop(dialogContext, true),
          style: FilledButton.styleFrom(backgroundColor: ReportColors.lost),
          child: const Text('Keluar'),
        ),
      ],
    ),
  );
  return result ?? false;
}
