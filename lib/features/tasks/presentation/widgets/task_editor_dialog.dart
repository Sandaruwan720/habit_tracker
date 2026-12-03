import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/providers/tasks_provider.dart';
import '../../domain/entities/task_entity.dart';

/// Modal dialog for creating or editing a one-time task.
Future<void> showTaskEditorDialog({
  required BuildContext context,
  required TasksProvider provider,
  TaskEntity? existingTask,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _TaskEditorDialog(
      provider: provider,
      existingTask: existingTask,
    ),
  );
}

class _TaskEditorDialog extends StatefulWidget {
  const _TaskEditorDialog({
    required this.provider,
    this.existingTask,
  });

  final TasksProvider provider;
  final TaskEntity? existingTask;

  @override
  State<_TaskEditorDialog> createState() => _TaskEditorDialogState();
}

class _TaskEditorDialogState extends State<_TaskEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late int _priority;
  DateTime? _dueOn;
  bool _saving = false;

  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    final t = widget.existingTask;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _descCtrl = TextEditingController(text: t?.description ?? '');
    _priority = t?.priority ?? 2;
    _dueOn = t?.dueOn ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueOn ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) {
      setState(() => _dueOn = picked);
    }
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (_isEditing) {
        final t = widget.existingTask!;
        await widget.provider.updateTask(
          t.copyWith(
            title: _titleCtrl.text.trim(),
            description:
                _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
            clearDescription: _descCtrl.text.trim().isEmpty,
            priority: _priority,
            dueOn: _dueOn,
            clearDueOn: _dueOn == null,
          ),
        );
      } else {
        await widget.provider.addTask(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          priority: _priority,
          dueOn: _dueOn,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      debugPrint('[TaskEditorDialog] Local save failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to save task on this device. Please try again.'),
            backgroundColor: Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF111827),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _isEditing ? 'Edit Task' : 'New Task',
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          if (_isEditing)
            IconButton(
              tooltip: 'Delete task',
              onPressed: _saving
                  ? null
                  : () async {
                      await widget.provider
                          .deleteTask(widget.existingTask!.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
              icon: const Icon(Icons.delete_outline_rounded,
                  color: Color(0xFFEF4444), size: 20),
            ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _titleCtrl,
                  autofocus: true,
                  style: GoogleFonts.plusJakartaSans(color: Colors.white),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Title is required' : null,
                  decoration: InputDecoration(
                    labelText: 'Task title',
                    labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: const Color(0xFF0B0F17),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF334155)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  style: GoogleFonts.plusJakartaSans(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Notes (optional)',
                    labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: const Color(0xFF0B0F17),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFF334155)),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Priority',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF94A3B8),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _priorityChip(1, 'Low', const Color(0xFF38BDF8)),
                    const SizedBox(width: 8),
                    _priorityChip(2, 'Medium', const Color(0xFFF59E0B)),
                    const SizedBox(width: 8),
                    _priorityChip(3, 'High', const Color(0xFFEF4444)),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Due Date',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF94A3B8),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      label: Text(_dueOn == null ? 'Pick Date' : _formatDate(_dueOn!)),
                      avatar: const Icon(Icons.calendar_today_rounded,
                          size: 14, color: Color(0xFF818CF8)),
                      backgroundColor: const Color(0xFF1E293B),
                      labelStyle: GoogleFonts.plusJakartaSans(
                          color: Colors.white, fontSize: 12),
                      onPressed: _pickDate,
                    ),
                    if (_dueOn != null)
                      ActionChip(
                        label: const Text('No Date'),
                        backgroundColor: const Color(0xFF0B0F17),
                        labelStyle: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF94A3B8), fontSize: 12),
                        onPressed: () => setState(() => _dueOn = null),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text('Cancel',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF94A3B8))),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF22C55E),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(_saving ? 'Saving...' : (_isEditing ? 'Save' : 'Add Task')),
        ),
      ],
    );
  }

  Widget _priorityChip(int value, String label, Color color) {
    final selected = _priority == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _priority = value),
      selectedColor: color.withValues(alpha: 0.25),
      backgroundColor: const Color(0xFF0B0F17),
      side: BorderSide(
          color: selected ? color : const Color(0xFF334155)),
      labelStyle: GoogleFonts.plusJakartaSans(
        color: selected ? color : const Color(0xFF94A3B8),
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}
