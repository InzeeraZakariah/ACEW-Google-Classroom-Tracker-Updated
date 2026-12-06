
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/report_downloader.dart';

class RegulationSetupScreen extends StatefulWidget {
  const RegulationSetupScreen({super.key});

  @override
  State<RegulationSetupScreen> createState() =>
      _RegulationSetupScreenState();
}

class _RegulationSetupScreenState extends State<RegulationSetupScreen> {
  List<Map<String, dynamic>> regulations = [];
  String? selectedRegulation;

  bool isLoadingRegulations = false;
  bool isDownloading = false;

  @override
  void initState() {
    super.initState();
    loadRegulations();
  }

  // Remove duplicate regulation names for dropdown display.
  List<Map<String, dynamic>> get uniqueRegulations {
    final seen = <String>{};

    return regulations.where((regulation) {
      final name = regulation["name"]?.toString().trim() ?? "";

      if (name.isEmpty || seen.contains(name)) {
        return false;
      }

      seen.add(name);
      return true;
    }).toList();
  }

  // Collect built-in and previously saved custom QA formats.
  List<String> get availableQaTypes {
    final types = <String>["Q&A", "MCQ"];

    for (final regulation in uniqueRegulations) {
      final parts = regulation["qa_parts"] as List? ?? [];

      for (final part in parts) {
        final type = part["type"]?.toString().trim() ?? "";

        if (type.isNotEmpty && !types.contains(type)) {
          types.add(type);
        }
      }
    }

    return types;
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> loadRegulations() async {
    if (mounted) {
      setState(() => isLoadingRegulations = true);
    }

    try {
      final data = await ApiService.getRegulations();

      if (!mounted) return;

      setState(() {
        regulations = data;

        final selectedExists = uniqueRegulations.any(
          (r) =>
              r["name"].toString().trim() ==
              selectedRegulation?.trim(),
        );

        if (!selectedExists) {
          selectedRegulation = null;
        }
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to load regulations: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }

    if (mounted) {
      setState(() => isLoadingRegulations = false);
    }
  }

  Map<String, dynamic>? get selectedRegulationData {
    if (selectedRegulation == null) return null;

    for (final regulation in uniqueRegulations) {
      if (regulation["name"].toString().trim() ==
          selectedRegulation!.trim()) {
        return regulation;
      }
    }

    return null;
  }

  Future<void> createRegulation() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => RegulationEditorDialog(
        availableTypes: availableQaTypes,
      ),
    );

    if (result == null) return;

    await submitRegulation(result);
  }

  Future<void> editRegulation() async {
    final existing = selectedRegulationData;

    if (existing == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Select a regulation first"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => RegulationEditorDialog(
        existing: existing,
        availableTypes: availableQaTypes,
      ),
    );

    if (result == null) return;

    await submitRegulation(
      result,
      keepSelectionName: result["name"],
    );
  }

  Future<void> deleteRegulation() async {
    if (selectedRegulation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Select a regulation first"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text("Delete \"$selectedRegulation\"?"),
        content: const Text(
          "This removes the regulation itself. Any subjects already "
          "scheduled against it (due dates, requirements) are left "
          "as-is — they just won't match anything in reports anymore, "
          "since the regulation they reference no longer exists.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ApiService.deleteRegulation(selectedRegulation!);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Regulation deleted")),
      );

      setState(() => selectedRegulation = null);

      await loadRegulations();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to delete regulation: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> submitRegulation(
    Map<String, dynamic> result, {
    String? keepSelectionName,
  }) async {
    try {
      await ApiService.saveRegulation(
        name: result["name"],
        qaParts: List<Map<String, String>>.from(
          result["qa_parts"],
        ),
        years: List<String>.from(result["years"]),
        departments: List<String>.from(result["departments"]),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Regulation saved")),
      );

      await loadRegulations();

      if (!mounted) return;

      setState(() {
        selectedRegulation =
            (keepSelectionName ?? result["name"]).toString().trim();
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to save regulation: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> downloadReport() async {
    if (selectedRegulation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Select a regulation first"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => isDownloading = true);

    try {
      await downloadDueDateReports(selectedRegulation!);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Pending and Completed reports downloaded",
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to download report: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }

    if (mounted) {
      setState(() => isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = selectedRegulationData;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Regulation Setup",
           textAlign: TextAlign.center,),
          centerTitle:true,
      ),
      
      body: Center(
        child: SizedBox(
          width: 650,
          child: ListView(
            padding: const EdgeInsets.all(30),
            children: [
              const Text(
                "Regulation Setup",
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 8),

              const Text(
                "A regulation defines the QA Part/Type structure and "
                "which Years/Departments it applies to (e.g. a 2025 "
                "regulation for Years I-II, CSE/IT). Due dates aren't "
                "set here — they're scheduled from the Academic "
                "Calendar, since a due date applies to whichever "
                "subjects the dean picks on a given date.",
                style: TextStyle(color: Colors.grey),
              ),

              const SizedBox(height: 25),

              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: uniqueRegulations.any(
                        (r) =>
                            r["name"].toString().trim() ==
                            selectedRegulation?.trim(),
                      )
                          ? selectedRegulation?.trim()
                          : null,
                      decoration: InputDecoration(
                        labelText: isLoadingRegulations
                            ? "Loading regulations..."
                            : "Regulation",
                        border: const OutlineInputBorder(),
                      ),
                      items: uniqueRegulations.map((r) {
                        final name =
                            r["name"].toString().trim();

                        return DropdownMenuItem<String>(
                          value: name,
                          child: Text(name),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() {
                          selectedRegulation = value;
                        });
                      },
                    ),
                  ),

                  const SizedBox(width: 10),

                  IconButton(
                    tooltip: "Edit Selected Regulation",
                    icon: const Icon(
                      Icons.edit,
                      color: Colors.indigo,
                    ),
                    onPressed: editRegulation,
                  ),

                  IconButton(
                    tooltip: "Delete Selected Regulation",
                    icon: const Icon(
                      Icons.delete,
                      color: Colors.red,
                    ),
                    onPressed: deleteRegulation,
                  ),

                  IconButton(
                    tooltip: "Create New Regulation",
                    icon: const Icon(
                      Icons.add_circle,
                      color: Colors.indigo,
                    ),
                    onPressed: createRegulation,
                  ),
                ],
              ),

              if (data != null) ...[
                const SizedBox(height: 20),

                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _summaryRow(
                          "Years",
                          (data["years"] as List?)?.isNotEmpty == true
                              ? (data["years"] as List).join(", ")
                              : "All years",
                        ),

                        _summaryRow(
                          "Departments",
                          (data["departments"] as List?)?.isNotEmpty == true
                              ? (data["departments"] as List).join(", ")
                              : "All departments",
                        ),

                        _summaryRow(
                          "QA Parts",
                          (data["qa_parts"] as List?)
                                  ?.map(
                                    (p) =>
                                        "${p["part"]} (${p["type"]})",
                                  )
                                  .join(", ") ??
                              "-",
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 25),

              ElevatedButton.icon(
                onPressed: isDownloading ? null : downloadReport,
                icon: const Icon(Icons.download),
                label: Text(
                  isDownloading
                      ? "Downloading..."
                      : "Download Due Date Report",
                ),
              ),

              const SizedBox(height: 10),

              Text(
                "Due dates and requirements for this regulation are "
                "set from the Academic Calendar screen.",
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// REGULATION EDITOR DIALOG
// ============================================================

class RegulationEditorDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final List<String> availableTypes;

  const RegulationEditorDialog({
    super.key,
    this.existing,
    this.availableTypes = const ["Q&A", "MCQ"],
  });

  @override
  State<RegulationEditorDialog> createState() =>
      _RegulationEditorDialogState();
}

class _RegulationEditorDialogState
    extends State<RegulationEditorDialog> {
  static const String addNewFormatValue = "__ADD_NEW_FORMAT__";

  late final TextEditingController nameController =
      TextEditingController(
    text: widget.existing?["name"]?.toString() ?? "",
  );

  late final TextEditingController yearsController =
      TextEditingController(
    text: (widget.existing?["years"] as List?)?.join(", ") ?? "",
  );

  late final TextEditingController departmentsController =
      TextEditingController(
    text: (widget.existing?["departments"] as List?)?.join(", ") ?? "",
  );

  late final List<QaPartRow> rows = (() {
    final existingParts = widget.existing?["qa_parts"] as List?;

    if (existingParts == null || existingParts.isEmpty) {
      return [QaPartRow()];
    }

    return existingParts.map((p) {
      final type = p["type"]?.toString() ?? "Q&A";

      return QaPartRow(
        part: p["part"]?.toString() ?? "",
        type: type,
      );
    }).toList();
  })();

  bool get isEditing => widget.existing != null;

  // Ensure each QA type appears only once.
  List<String> get qaTypeOptions {
    final types = <String>["Q&A", "MCQ"];

    for (final type in widget.availableTypes) {
      final cleaned = type.trim();

      if (cleaned.isNotEmpty &&
          cleaned != addNewFormatValue &&
          !types.contains(cleaned)) {
        types.add(cleaned);
      }
    }

    for (final row in rows) {
      final cleaned = row.type.trim();

      if (cleaned.isNotEmpty &&
          cleaned != addNewFormatValue &&
          !types.contains(cleaned)) {
        types.add(cleaned);
      }
    }

    return types;
  }

  void addRow() {
    setState(() {
      rows.add(QaPartRow());
    });
  }

  void removeRow(int index) {
    setState(() {
      rows[index].dispose();
      rows.removeAt(index);
    });
  }

  List<String> parseTextList(String text) {
    return text
        .split(",")
        .map((piece) => piece.trim())
        .where((piece) => piece.isNotEmpty)
        .toList();
  }

  void save() {
    final name = nameController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Regulation name is required"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final qaParts = <Map<String, String>>[];

    for (final row in rows) {
      final part = row.partController.text.trim();

      if (part.isEmpty) continue;

      final type = row.isAddingCustomType
          ? row.customTypeController.text.trim()
          : row.type.trim();

      if (type.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Enter a QA format for every Part"),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      qaParts.add({
        "part": part.toUpperCase(),
        "type": type,
      });
    }

    if (qaParts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Add at least one Part"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    Navigator.pop(context, {
      "name": name,
      "qa_parts": qaParts,
      "years": parseTextList(yearsController.text),
      "departments": parseTextList(departmentsController.text),
    });
  }

  @override
  void dispose() {
    nameController.dispose();
    yearsController.dispose();
    departmentsController.dispose();

    for (final row in rows) {
      row.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        isEditing ? "Edit Regulation" : "New Regulation",
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: "Regulation Name",
                  hintText: "Example: 2025",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                "Applies To",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 4),

              const Text(
                "Leave blank to apply to every year or department.",
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                ),
              ),

              const SizedBox(height: 10),

              TextField(
                controller: yearsController,
                decoration: const InputDecoration(
                  labelText: "Years",
                  hintText: "Example: I, II",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 15),

              TextField(
                controller: departmentsController,
                decoration: const InputDecoration(
                  labelText: "Departments",
                  hintText: "Example: CSE, IT",
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 20),

              const Text(
                "QA Parts (applied to every required unit)",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 10),

              ...rows.asMap().entries.map((entry) {
                final index = entry.key;
                final row = entry.value;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 90,
                            child: TextField(
                              controller: row.partController,
                              decoration: const InputDecoration(
                                labelText: "Part",
                                hintText: "A",
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),

                          const SizedBox(width: 10),

                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: row.isAddingCustomType
                                  ? addNewFormatValue
                                  : row.type,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: "Type",
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                ...qaTypeOptions.map(
                                  (type) => DropdownMenuItem<String>(
                                    value: type,
                                    child: Text(type),
                                  ),
                                ),
                                const DropdownMenuItem<String>(
                                  value: addNewFormatValue,
                                  child: Text("Add New Format..."),
                                ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;

                                setState(() {
                                  if (value == addNewFormatValue) {
                                    row.isAddingCustomType = true;
                                    row.customTypeController.clear();
                                  } else {
                                    row.isAddingCustomType = false;
                                    row.type = value;
                                    row.customTypeController.clear();
                                  }
                                });
                              },
                            ),
                          ),

                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle,
                              color: Colors.red,
                            ),
                            onPressed: rows.length > 1
                                ? () => removeRow(index)
                                : null,
                          ),
                        ],
                      ),

                      if (row.isAddingCustomType) ...[
                        const SizedBox(height: 8),

                        TextField(
                          controller: row.customTypeController,
                          decoration: const InputDecoration(
                            labelText: "New QA Format",
                            hintText: "Example: Brief Answer",
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),

              TextButton.icon(
                onPressed: addRow,
                icon: const Icon(Icons.add),
                label: const Text("Add Part"),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Cancel"),
        ),

        ElevatedButton(
          onPressed: save,
          child: const Text("Save"),
        ),
      ],
    );
  }
}

// ============================================================
// QA PART ROW
// ============================================================

class QaPartRow {
  final TextEditingController partController =
      TextEditingController();

  final TextEditingController customTypeController =
      TextEditingController();

  String type;
  bool isAddingCustomType;

  QaPartRow({
    String part = "",
    this.type = "Q&A",
    this.isAddingCustomType = false,
  }) {
    partController.text = part;
  }

  void dispose() {
    partController.dispose();
    customTypeController.dispose();
  }
}

// ============================================================
// SHARED HELPER
// ============================================================

List<int> parseNumberList(String text) {
  final numberPattern = RegExp(r'(\d+)');

  return text
      .split(",")
      .map((piece) => piece.trim())
      .where((piece) => piece.isNotEmpty)
      .map((piece) => numberPattern.firstMatch(piece))
      .whereType<RegExpMatch>()
      .map((match) => int.parse(match.group(1)!))
      .toList();
}
