import 'package:flutter/material.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/theme/app_colors.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Manage internal staff accounts and weekly shifts (`staff_shifts`).
class AdminShiftsScreen extends StatelessWidget {
  const AdminShiftsScreen({super.key, required this.controller});

  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final shifts = controller.shifts;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Kelola Jadwal Shift Petugas'),
            actions: [
              IconButton(
                tooltip: 'Tambah Akun Petugas',
                onPressed: () => _showAddStaffAccountDialog(context),
                icon: const Icon(Icons.person_add_alt_1_rounded),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            onPressed: () => _showAddShiftDialog(context),
            icon: const Icon(Icons.add),
            label: const Text('Tambah Shift'),
          ),
          body: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: shifts.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final shift = shifts[index];
              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: Text(
                    shift.staffName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${shift.staffRole.displayName} • ${shift.dayName} (${shift.startTime}–${shift.endTime})',
                  ),
                  trailing: Switch(
                    value: shift.isActive,
                    activeThumbColor: AppColors.primary,
                    onChanged: (_) =>
                        controller.toggleShiftActive(shift.shiftId),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showAddShiftDialog(BuildContext context) async {
    final shift = await showDialog<AdminStaffShift>(
      context: context,
      builder: (context) =>
          _AddShiftDialog(staffMembers: controller.staffMembers),
    );
    if (shift != null) {
      controller.addShift(shift);
    }
  }

  Future<void> _showAddStaffAccountDialog(BuildContext context) async {
    final values = await showDialog<_InternalStaffValues>(
      context: context,
      builder: (context) => const _AddInternalStaffDialog(),
    );
    if (values == null) return;

    try {
      await controller.createInternalStaff(
        email: values.email,
        password: values.password,
        fullName: values.fullName,
        phoneNumber: values.phoneNumber,
        role: values.role,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Akun petugas berhasil dibuat.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal membuat akun: $e')),
      );
    }
  }
}

class _InternalStaffValues {
  const _InternalStaffValues({
    required this.email,
    required this.password,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
  });

  final String email;
  final String password;
  final String fullName;
  final String phoneNumber;
  final UserRole role;
}

class _AddInternalStaffDialog extends StatefulWidget {
  const _AddInternalStaffDialog();

  @override
  State<_AddInternalStaffDialog> createState() =>
      _AddInternalStaffDialogState();
}

class _AddInternalStaffDialogState extends State<_AddInternalStaffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  UserRole _role = UserRole.nurse;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Akun Petugas Internal'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Wajib diisi' : null,
              ),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) =>
                    v == null || !v.contains('@') ? 'Email tidak valid' : null,
              ),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
                validator: (v) =>
                    v == null || v.length < 6 ? 'Minimal 6 karakter' : null,
              ),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Nomor Telepon'),
              ),
              DropdownButtonFormField<UserRole>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Peran'),
                items: const [
                  UserRole.nurse,
                  UserRole.physiotherapist,
                  UserRole.labAnalyst,
                  UserRole.pharmacist,
                  UserRole.courier,
                ].map((role) {
                  return DropdownMenuItem(
                    value: role,
                    child: Text(role.displayName),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _role = value);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop(_InternalStaffValues(
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
              fullName: _nameCtrl.text.trim(),
              phoneNumber: _phoneCtrl.text.trim(),
              role: _role,
            ));
          },
          child: const Text('Buat Akun'),
        ),
      ],
    );
  }
}

class _AddShiftDialog extends StatefulWidget {
  const _AddShiftDialog({this.staffMembers = const []});

  final List<AdminStaffMember> staffMembers;

  @override
  State<_AddShiftDialog> createState() => _AddShiftDialogState();
}

class _AddShiftDialogState extends State<_AddShiftDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  AdminStaffMember? _selectedStaff;
  UserRole _role = UserRole.nurse;
  int _dayOfWeek = 1;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Jadwal Shift'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.staffMembers.isNotEmpty)
              DropdownButtonFormField<AdminStaffMember>(
                initialValue: _selectedStaff,
                decoration: const InputDecoration(labelText: 'Pilih Petugas'),
                items: widget.staffMembers
                    .map(
                      (m) => DropdownMenuItem(
                        value: m,
                        child: Text('${m.fullName} (${m.role.displayName})'),
                      ),
                    )
                    .toList(),
                validator: (v) => v == null ? 'Wajib dipilih' : null,
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _selectedStaff = val;
                    _nameCtrl.text = val.fullName;
                    _role = val.role;
                  });
                },
              )
            else
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Petugas'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
            const SizedBox(height: 8),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Peran Petugas'),
              items: const [
                UserRole.nurse,
                UserRole.physiotherapist,
                UserRole.labAnalyst,
                UserRole.pharmacist,
                UserRole.courier,
              ]
                  .map(
                    (r) => DropdownMenuItem(value: r, child: Text(r.displayName)),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _role = val);
              },
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _dayOfWeek,
              decoration: const InputDecoration(labelText: 'Hari'),
              items: const [
                DropdownMenuItem(value: 1, child: Text('Senin')),
                DropdownMenuItem(value: 2, child: Text('Selasa')),
                DropdownMenuItem(value: 3, child: Text('Rabu')),
                DropdownMenuItem(value: 4, child: Text('Kamis')),
                DropdownMenuItem(value: 5, child: Text('Jumat')),
                DropdownMenuItem(value: 6, child: Text('Sabtu')),
                DropdownMenuItem(value: 7, child: Text('Minggu')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _dayOfWeek = val);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final selected = _selectedStaff;
            Navigator.of(context).pop(
              AdminStaffShift(
                shiftId: 'sh-${DateTime.now().millisecondsSinceEpoch}',
                staffUid:
                    selected?.uid ??
                    'staff-${DateTime.now().millisecondsSinceEpoch}',
                staffName: selected?.fullName ?? _nameCtrl.text.trim(),
                staffRole: selected?.role ?? _role,
                dayOfWeek: _dayOfWeek,
                startTime: '08:00',
                endTime: '16:00',
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
