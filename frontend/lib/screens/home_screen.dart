import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:data_table_2/data_table_2.dart';
import '../models/classroom_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/manage_filters_dialog.dart';
import 'dean_settings_screen.dart';
import 'academic_calendar_screen.dart'; // ScheduleCompletionScreen and NamingCheckScreen

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class BlinkingCredits extends StatefulWidget {
  const BlinkingCredits({super.key});

  @override
  State<BlinkingCredits> createState() => _BlinkingCreditsState();
}

// Blinking names in AppBar
class _BlinkingCreditsState extends State<BlinkingCredits>
    with SingleTickerProviderStateMixin {
  static const _credits = [
    ("Developed By", "Inzeera Z"),
    ("Supported By", "Dr. Dev R Newlin"),
  ];

  late final AnimationController _controller;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    // fade in -> fade out -> switch to the next credit -> repeat
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) _controller.reverse();
        });
      } else if (status == AnimationStatus.dismissed) {
        setState(() => _index = (_index + 1) % _credits.length);
        _controller.forward();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (label, name) = _credits[_index];
    final style = Theme.of(context)
        .textTheme
        .labelSmall
        ?.copyWith(color: AppColors.teal);

    return FadeTransition(
      opacity: _controller,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: "$label  "),
            TextSpan(
              text: name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
// Small dashboard card (Classes / Staff)
class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: Colors.white),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeScreenState extends State<HomeScreen> {
  List<ClassroomModel> records = [];

  bool isLoading = false;

  int totalClasses = 0;
  int totalStaff = 0;
  int completedStaff = 0;
  int pendingStaff = 0;

  String? selectedDepartment;
  String? selectedYear;
  String? selectedSection;

  // Dropdown options come from the backend /filters route. Add or
  // remove them with the Manage button next to the Section dropdown.
  List<String> departments = [];
  List<String> years = [];
  List<String> sections = [];

  @override
  void initState() {
    super.initState();

    loadFilters();
  }

  // Load Departments, Years, Sections
  Future<void> loadFilters() async {
    final data = await ApiService.fetchFilters();

    setState(() {
      departments = List<String>.from(data["departments"]);
      years = List<String>.from(data["years"]);
      sections = List<String>.from(data["sections"]);
    });
  }
  // Reload the lists and drop any selection that no longer exists —
  // a dropdown throws if its value is not one of its items.
  Future<void> refreshFilters() async {
    try {
      await loadFilters();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to reload filters: $e"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      if (!departments.contains(selectedDepartment)) selectedDepartment = null;
      if (!years.contains(selectedYear)) selectedYear = null;
      if (!sections.contains(selectedSection)) selectedSection = null;
    });
  }

  // Add / remove departments, years and sections
  Future<void> openManageFilters() async {
    await showDialog(
      context: context,
      builder: (_) => const ManageFiltersDialog(),
    );

    if (!mounted) return;
    await refreshFilters();
  }

  // Open Settings, then pick up anything changed there
  Future<void> openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DeanSettingsScreen()),
    );

    if (!mounted) return;
    await refreshFilters();
  }

  // Fetch Google Classroom Data
  Future<void> fetchData({
    String? department,
    String? year,
    String? section,
  }) async {
    setState(() {
      isLoading = true;
    });

    try {
      final data = await ApiService.fetchClassroomData(
        department: department,
        year: year,
        section: section,
      );

      setState(() {
        records = data;
        totalClasses = data.map((e) => e.className).toSet().length;
        totalStaff = data.length;
        completedStaff =
            data.where((e) => e.pending.status == "Completed").length;

        pendingStaff = totalStaff - completedStaff;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
    setState(() {
      isLoading = false;
    });
  }

  // Download Excel Report
  Future<void> downloadExcel() async {
    try {
      final response = await ApiService.downloadExcel(
        department: selectedDepartment,
        year: selectedYear,
        section: selectedSection,
      );

      await FileSaver.instance.saveFile(
        name: "Google_Classroom_Report",
        bytes: Uint8List.fromList(response.bodyBytes),
        ext: "xlsx",
        mimeType: MimeType.microsoftExcel,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Excel downloaded for one class successfully."),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
  }

  // Download All Classes Excel
  Future<void> downloadAllExcel() async {
    try {
      final response = await ApiService.downloadAllExcel();

      if (response.statusCode != 200) {
        throw Exception("Server returned ${response.statusCode}");
      }

      // Saved with FileSaver like the single-class download — works on
      // web and on the Windows desktop app (dart:html does not).
      await FileSaver.instance.saveFile(
        name: "Google_Classroom_All_Classes",
        bytes: Uint8List.fromList(response.bodyBytes),
        ext: "xlsx",
        mimeType: MimeType.microsoftExcel,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Excel downloaded for all classes successfully."),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
      );
    }
  }

  // Compact dropdown with a fixed width
  Widget _filterDropdown({
    required String label,
    required double width,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        isDense: true,
        style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
        decoration: InputDecoration(labelText: label),
        items: items
            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  // Compact action button
  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    required ButtonStyle style,
    bool outlined = false,
  }) {
    final child = Text(label, style: const TextStyle(fontSize: 12.5));
    final icn = Icon(icon, size: 16);

    return outlined
        ? OutlinedButton.icon(
            onPressed: onPressed, icon: icn, label: child, style: style)
        : ElevatedButton.icon(
            onPressed: onPressed, icon: icn, label: child, style: style);
  }

  // UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        flexibleSpace: const GradientHeader(),
        leading: IconButton(
          icon: const Icon(Icons.info_outline),
          tooltip: "About",
          onPressed: showAboutDialogBox,
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "ACEW Classroom Tracker",
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Flexible(child: BlinkingCredits()),
          ],
        ),
        centerTitle:true,
        
        actions: [
          // Settings
          IconButton(
            tooltip: "Settings",
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: openSettings,
          ),

          // Records pill
          Container(
            margin: const EdgeInsets.only(right: 15),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.teal.withOpacity(0.6)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.storage, size: 16, color: AppColors.teal),
                const SizedBox(width: 6),
                Text(
                  "Records : ${records.length}",
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),

      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Filters (compact, fixed width)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _filterDropdown(
                    label: "Department",
                    width: 450,
                    value: selectedDepartment,
                    items: departments,
                    onChanged: (v) => setState(() => selectedDepartment = v),
                  ),
                  _filterDropdown(
                    label: "Year",
                    width: 450,
                    value: selectedYear,
                    items: years,
                    onChanged: (v) => setState(() => selectedYear = v),
                  ),
                  _filterDropdown(
                    label: "Section",
                    width: 450,
                    value: selectedSection,
                    items: sections,
                    onChanged: (v) => setState(() => selectedSection = v),
                  ),

                  // Add / remove departments, years and sections
                  Tooltip(
                    message: "Add / remove departments, years, sections",
                    child: OutlinedButton.icon(
                      onPressed: openManageFilters,
                      icon: const Icon(Icons.tune, size: 16),
                      label: const Text("Manage",
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Main actions
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 25,
                runSpacing: 25,
                children: [
                  _actionButton(
                    label: "View Records",
                    icon: Icons.search,
                    style: AppButtons.filled(AppColors.blue),
                    onPressed: () => fetchData(
                      department: selectedDepartment,
                      year: selectedYear,
                      section: selectedSection,
                    ),
                  ),
                  _actionButton(
                    label: "Excel for One class",
                    icon: Icons.table_view,
                    style: AppButtons.filled(AppColors.purple),
                    onPressed: records.isEmpty ? null : downloadExcel,
                  ),
                  _actionButton(
                    label: "All Classes",
                    icon: Icons.download,
                    style: AppButtons.filled(AppColors.blue),
                    onPressed: downloadAllExcel,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Schedule + naming checks
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 25,
                runSpacing: 25,
                children: [
                  _actionButton(
                    label: "Check Schedule Completion",
                    icon: Icons.fact_check,
                    outlined: true,
                    style: AppButtons.tinted(AppColors.green),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ScheduleCompletionScreen(),
                        ),
                      );
                    },
                  ),
                  _actionButton(
                    label: "Check Naming Mismatches",
                    icon: Icons.spellcheck,
                    outlined: true,
                    style: AppButtons.tinted(AppColors.teal),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NamingCheckScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Loading
            if (isLoading)
              const Expanded(
                child: Center(
                  child: SpinKitFadingCircle(color: AppColors.teal, size: 60),
                ),
              )
            else
              Expanded(
                child: Column(
                  children: [
                    // Dashboard Cards
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 25,
                        runSpacing: 25,
                        children: [
                          _StatCard(
                            title: "Classes",
                            value: totalClasses.toString(),
                            icon: Icons.groups,
                            color: AppColors.blue,
                          ),
                          _StatCard(
                            title: "Staff",
                            value: totalStaff.toString(),
                            icon: Icons.person,
                            color: AppColors.purple,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Table
                    Expanded(
                      child: records.isEmpty
                          ? const Center(
                              child: Text(
                                "Click 'View Records' to load records.",
                                style: TextStyle(
                                  fontSize: 16,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            )
                          : buildTable(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Staff Table
  // Name cells wrap onto up to 3 lines, and show the full text on
  // hover / long-press if it is still too long to fit.
  DataCell _nameCell(String text) {
    return DataCell(
      Tooltip(
        message: text,
        child: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget buildTable() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: DataTable2(
        columnSpacing: 16,
        horizontalMargin: 16,
        minWidth: 1500,
        // Taller rows (the default is 48) so long class / staff /
        // subject names wrap onto a few lines instead of being cut off.
        dataRowHeight: 80,
        headingRowHeight: 52,
        headingRowColor: WidgetStateProperty.all(AppColors.surfaceHigh),
        headingTextStyle: const TextStyle(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        dataTextStyle: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 13,
        ),
        dividerThickness: 0.5,

        // Name columns get the extra width; the button columns stay
        // narrow.
        columns: const [
          DataColumn2(label: Text("Class"), size: ColumnSize.L),
          DataColumn2(label: Text("Staff"), size: ColumnSize.M),
          DataColumn2(label: Text("Subject"), size: ColumnSize.L),
          DataColumn2(label: Text("Notes"), size: ColumnSize.S),
          DataColumn2(label: Text("Assignments"), size: ColumnSize.S),
          DataColumn2(label: Text("Q&A"), size: ColumnSize.S),
          DataColumn2(label: Text("Duplicates"), size: ColumnSize.S),
        ],

        rows: records.map((record) {
          return DataRow(
            cells: [
              _nameCell(record.className),
              _nameCell(record.staffName),
              _nameCell(record.subject),
              // Notes
              DataCell(
                ElevatedButton(
                  onPressed: () => showNotesDialog(record),
                  child: Text("View (${record.notes.length})"),
                ),
              ),

              // Assignments
              DataCell(
                ElevatedButton(
                  onPressed: () => showAssignmentDialog(record),
                  child: Text("View (${record.assignments.length})"),
                ),
              ),
              // QA
              DataCell(
                ElevatedButton(
                  onPressed: () => showQADialog(record),
                  child: Text("View (${record.qa.length})"),
                ),
              ),
              // Duplicate Uploads
              DataCell(
                ElevatedButton(
                  onPressed: () => showDuplicateDialog(record),
                  child: const Text("View"),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  // Notes Dialog
  void showNotesDialog(ClassroomModel record) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Notes Uploaded"),
        content: SizedBox(
          width: 500,
          child: record.notes.isEmpty
              ? const Text("No Notes Uploaded")
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: record.notes.length,
                  itemBuilder: (_, index) {
                    final item = record.notes[index];
                    return ListTile(
                      leading: const Icon(Icons.menu_book),
                      title: Text(item.title),
                      subtitle: Text(item.date),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  // Assignment Dialog
  void showAssignmentDialog(ClassroomModel record) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Assignments"),
        content: SizedBox(
          width: 500,
          child: record.assignments.isEmpty
              ? const Text("No Assignments Uploaded")
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: record.assignments.length,
                  itemBuilder: (_, index) {
                    final item = record.assignments[index];
                    return ListTile(
                      leading: const Icon(Icons.assignment),
                      title: Text(item.title),
                      subtitle: Text(item.date),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  // QA Dialog
  void showQADialog(ClassroomModel record) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Question & Answer"),
        content: SizedBox(
          width: 550,
          child: record.qa.isEmpty
              ? const Text("No QA Uploaded")
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: record.qa.length,
                  itemBuilder: (_, index) {
                    final item = record.qa[index];

                    // Show the exact title as it appears in Google
                    // Classroom. Fall back to the parsed Unit/Part/Type
                    // composite only if the raw title is ever missing.
                    final label = item.title.isNotEmpty
                        ? item.title
                        : [
                            item.unit,
                            item.part,
                            item.qaType,
                          ].where((piece) => piece.isNotEmpty).join(" ");

                    return ListTile(
                      leading: const Icon(Icons.quiz),
                      title: Text(label),
                      subtitle: Text(item.date),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  // Duplicate Dialog
  void showDuplicateDialog(ClassroomModel record) {
    final duplicates = <String>[];
    for (final item in record.duplicates.notes) {
      duplicates.add("${item.label} (${item.count} times)");
    }
    for (final item in record.duplicates.assignments) {
      duplicates.add("${item.label} (${item.count} times)");
    }
    for (final item in record.duplicates.qa) {
      duplicates.add("${item.label} (${item.count} times)");
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Duplicate Uploads"),
        content: SizedBox(
          width: 500,
          child: duplicates.isEmpty
              ? const Text("No Duplicate Uploads")
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: duplicates.length,
                  itemBuilder: (_, index) {
                    return ListTile(
                      leading: const Icon(Icons.copy, color: Colors.orange),
                      title: Text(duplicates[index]),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  // About Dialog
  void showAboutDialogBox() {
    const sectionStyle = TextStyle(
      fontWeight: FontWeight.bold,
      fontSize: 18,
      color: AppColors.teal,
    );

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.teal),
              SizedBox(width: 10),
              Text("About"),
            ],
          ),
          content: SizedBox(
            width: 650,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Center(
                    child: Text(
                      "ACEW Google Classroom Tracker",
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  SizedBox(height: 5),

                  Center(
                    child: Text(
                      "Version 1.0",
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),

                  Divider(height: 30),

                  Text(
                    "ACEW Google Classroom Tracker is an academic monitoring platform developed to help administrators, Heads of Departments, and faculty efficiently monitor Google Classroom activities across all courses and batches. The system automatically collects classroom data and presents it through an organized dashboard, enabling better curriculum tracking and academic transparency.",
                    textAlign: TextAlign.justify,
                  ),

                  SizedBox(height: 20),

                  Text("Key Features", style: sectionStyle),

                  SizedBox(height: 10),

                  Text(
                    "• Track Notes, Assignments, and Question & Answer materials",
                  ),
                  Text("• Monitor unit-wise academic progress"),
                  Text("• Identify pending coursework and incomplete uploads"),
                  Text("• Generate structured reports for departments"),
                  Text("• Real-time integration with Google Classroom"),
                  Text("• Centralized dashboard for academic monitoring"),

                  SizedBox(height: 25),

                  Text("Leadership & Administrative Support",
                      style: sectionStyle),

                  SizedBox(height: 10),

                  Text(
                    "This platform was developed with the support and encouragement of the institution's leadership.",
                  ),

                  SizedBox(height: 10),

                  Text("Chairman : Dr. T. Krishnaswamy"),
                  Text("Principal : Dr. S. Joseph Jawhar"),
                  Text("Director : Er. K. S. Dharun Surath"),

                  Text("Dean : Dr. Dev R. Newlin"),

                  SizedBox(height: 25),

                  Text("Development", style: sectionStyle),

                  SizedBox(height: 10),

                  Text(
                    "Developed By",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),

                  Text("Ms. Inzeera Z"),

                  SizedBox(height: 10),

                  Text(
                    "Department",
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),

                  Text("B.Tech (Hons.) Artificial Intelligence & Data Science"),

                  SizedBox(height: 10),

                  Text("Batch", style: TextStyle(fontWeight: FontWeight.bold)),

                  Text("2023–2027"),

                  Divider(height: 30),

                  Center(
                    child: Text(
                      "Arunachala College of Engineering for Women (ACEW)",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),

                  SizedBox(height: 8),

                  Center(
                    child: Text(
                      "Empowering academic excellence through digital innovation.",
                      style: TextStyle(
                        fontStyle: FontStyle.italic,
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 16),
              label: const Text("Close"),
            ),
          ],
        );
      },
    );
  }
}
