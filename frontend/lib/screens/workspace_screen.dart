import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../services/api_service.dart';

class WorkspaceScreen extends StatefulWidget {
  final int subjectId;
  final String subjectName;

  const WorkspaceScreen({
    super.key,
    required this.subjectId,
    required this.subjectName,
  });

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;

  // Documents & Chat state
  List<dynamic> documents = [];
  Set<int> selectedDocIds = {}; // Empty = All PDFs selected
  List<dynamic> messages = [];
  String userInitial = 'U';
  bool uploadingPdf = false;
  bool sendingChat = false;
  final _chatController = TextEditingController();

  List<int>? get _activeDocIds =>
      selectedDocIds.isEmpty ? null : selectedDocIds.toList();

  // Voice Input
  final SpeechToText _speech = SpeechToText();
  bool isListening = false;

  // Summary state
  String? summaryText;
  bool loadingSummary = false;

  // Practice (MCQ + Essay) state
  List<dynamic> mcqQuestions = [];
  Map<int, String> selectedMcqAnswers = {};
  bool mcqSubmitted = false;
  bool loadingQuiz = false;

  List<dynamic> essayQuestions = [];
  Map<int, TextEditingController> essayControllers = {};
  Map<int, Map<String, dynamic>> essayGrades = {};
  List<dynamic> pastScores = [];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _chatController.dispose();
    for (final c in essayControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final initial = await ApiService.getUserInitial();
    final docs = await ApiService.getDocuments(widget.subjectId);
    final msgs = await ApiService.getMessages(widget.subjectId);
    final scores = await ApiService.getScores(widget.subjectId);
    if (!mounted) return;
    setState(() {
      userInitial = initial;
      documents = docs;
      messages = msgs;
      pastScores = scores;
    });
  }

  Future<void> _pickAndUploadPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty) return;

    setState(() => uploadingPdf = true);
    int successCount = 0;
    String? lastError;

    for (final file in files) {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) continue;
      final err = await ApiService.uploadPdf(
        widget.subjectId,
        file.name,
        bytes,
      );
      if (err == null) {
        successCount++;
      } else {
        lastError = err;
      }
    }

    if (!mounted) return;
    setState(() => uploadingPdf = false);

    if (successCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            successCount == 1
                ? 'Uploaded "${files.first.name}" successfully!'
                : 'Uploaded $successCount PDFs successfully!',
          ),
        ),
      );
      final docs = await ApiService.getDocuments(widget.subjectId);
      if (mounted) setState(() => documents = docs);
    } else if (lastError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lastError), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _deleteDocOptimistic(int index) async {
    final removed = documents[index];
    final id = removed['id'] as int;
    setState(() {
      documents.removeAt(index);
      selectedDocIds.remove(id);
    });
    final ok = await ApiService.deleteDocument(widget.subjectId, id);
    if (!ok && mounted) {
      setState(() => documents.insert(index, removed));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete PDF.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _toggleVoice() async {
    if (isListening) {
      await _speech.stop();
      setState(() => isListening = false);
      return;
    }
    final available = await _speech.initialize();
    if (!available) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone not available')),
        );
      }
      return;
    }
    setState(() => isListening = true);
    await _speech.listen(
      onResult: (res) {
        setState(() => _chatController.text = res.recognizedWords);
      },
    );
  }

  Future<void> _sendChat() async {
    final q = _chatController.text.trim();
    if (q.isEmpty || sendingChat) return;

    _chatController.clear();
    setState(() {
      messages.add({'role': 'user', 'content': q});
      sendingChat = true;
    });

    try {
      final reply = await ApiService.sendMessage(
        widget.subjectId,
        q,
        documentIds: _activeDocIds,
      );
      if (!mounted) return;
      if (reply != null) {
        setState(() => messages.add(reply));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => sendingChat = false);
    }
  }

  Future<void> _generateSummary() async {
    setState(() => loadingSummary = true);
    try {
      final s = await ApiService.getSummary(
        widget.subjectId,
        documentIds: _activeDocIds,
      );
      if (mounted) setState(() => summaryText = s);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loadingSummary = false);
    }
  }

  Future<void> _loadMcqQuiz() async {
    setState(() {
      loadingQuiz = true;
      mcqSubmitted = false;
      selectedMcqAnswers.clear();
    });
    try {
      final qs = await ApiService.generateMcqQuiz(
        widget.subjectId,
        documentIds: _activeDocIds,
      );
      if (mounted) setState(() => mcqQuestions = qs);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loadingQuiz = false);
    }
  }

  Future<void> _submitMcqQuiz() async {
    int score = 0;
    for (int i = 0; i < mcqQuestions.length; i++) {
      if (selectedMcqAnswers[i] == mcqQuestions[i]['correct_answer']) {
        score++;
      }
    }
    setState(() => mcqSubmitted = true);
    await ApiService.saveScore(
      widget.subjectId,
      'mcq',
      score,
      mcqQuestions.length,
    );
    final scores = await ApiService.getScores(widget.subjectId);
    if (mounted) setState(() => pastScores = scores);
  }

  Future<void> _loadEssayQuestions() async {
    setState(() {
      loadingQuiz = true;
      essayGrades.clear();
    });
    try {
      final qs = await ApiService.generateEssayQuestions(
        widget.subjectId,
        documentIds: _activeDocIds,
      );
      for (final c in essayControllers.values) {
        c.dispose();
      }
      essayControllers = {
        for (int i = 0; i < qs.length; i++) i: TextEditingController(),
      };
      if (mounted) setState(() => essayQuestions = qs);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loadingQuiz = false);
    }
  }

  Future<void> _gradeEssay(int index) async {
    final answer = essayControllers[index]?.text.trim() ?? '';
    if (answer.isEmpty) return;

    final q = essayQuestions[index];
    try {
      final res = await ApiService.gradeEssay(
        widget.subjectId,
        q['question'],
        q['model_answer'],
        answer,
      );
      await ApiService.saveScore(
        widget.subjectId,
        'essay',
        res['score'] ?? 0,
        10,
      );
      final scores = await ApiService.getScores(widget.subjectId);
      if (mounted) {
        setState(() {
          essayGrades[index] = res;
          pastScores = scores;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not grade answer')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 850;
    final isMobile = width < 700;

    final pages = [
      _buildChatTab(),
      _buildSummaryTab(),
      _buildPracticeTab(),
    ];

    final activeSourceLabel = documents.isEmpty
        ? 'Sources (0)'
        : (selectedDocIds.isEmpty
            ? 'All PDFs (${documents.length})'
            : '${selectedDocIds.length}/${documents.length} PDFs');

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: isWide
          ? null
          : Drawer(
              width: 310,
              child: SafeArea(child: _buildSourcesPanel(isDrawer: true)),
            ),
      appBar: AppBar(
        title: Text(widget.subjectName),
        actions: [
          if (!isWide)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.tonalIcon(
                onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                icon: const Icon(Icons.folder_copy_outlined, size: 18),
                label: Text(activeSourceLabel),
              ),
            ),
        ],
        bottom: isMobile
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildWebTab(0, Icons.chat_bubble_outline, 'AI Chat'),
                    _buildWebTab(1, Icons.summarize_outlined, 'Summary'),
                    _buildWebTab(2, Icons.quiz_outlined, 'Practice & Quiz'),
                  ],
                ),
              ),
      ),
      body: isWide
          ? Row(
              children: [
                SizedBox(
                  width: 300,
                  child: _buildSourcesPanel(isDrawer: false),
                ),
                VerticalDivider(
                  width: 1,
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 920),
                      child: IndexedStack(index: _currentIndex, children: pages),
                    ),
                  ),
                ),
              ],
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: IndexedStack(index: _currentIndex, children: pages),
              ),
            ),
      bottomNavigationBar: isMobile
          ? NavigationBar(
              selectedIndex: _currentIndex,
              onDestinationSelected: (i) => setState(() => _currentIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.chat_bubble_outline),
                  selectedIcon: Icon(Icons.chat_bubble),
                  label: 'AI Chat',
                ),
                NavigationDestination(
                  icon: Icon(Icons.summarize_outlined),
                  selectedIcon: Icon(Icons.summarize),
                  label: 'Summary',
                ),
                NavigationDestination(
                  icon: Icon(Icons.quiz_outlined),
                  selectedIcon: Icon(Icons.quiz),
                  label: 'Practice',
                ),
              ],
            )
          : null,
    );
  }

  Widget _buildSourcesPanel({required bool isDrawer}) {
    final isAll = selectedDocIds.isEmpty;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      color: colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 10),
            child: Row(
              children: [
                const Icon(Icons.folder_copy, color: Colors.indigo, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sources (${documents.length})',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (isDrawer)
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FilledButton.icon(
              onPressed: uploadingPdf ? null : _pickAndUploadPdf,
              icon: uploadingPdf
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.upload_file, size: 18),
              label: Text(
                uploadingPdf ? 'Extracting text...' : 'Upload PDF(s)',
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (documents.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                tileColor: isAll
                    ? colorScheme.primaryContainer.withValues(alpha: 0.6)
                    : null,
                leading: Checkbox(
                  value: isAll,
                  onChanged: (_) => setState(() => selectedDocIds.clear()),
                ),
                title: const Text(
                  'All PDFs',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  isAll
                      ? 'Using all ${documents.length} PDF(s)'
                      : '${selectedDocIds.length} of ${documents.length} selected',
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () => setState(() => selectedDocIds.clear()),
              ),
            ),
          const Divider(height: 16),
          Expanded(
            child: documents.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No PDFs yet.\nTap "Upload PDF(s)" to add lecture notes or past papers.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    itemCount: documents.length,
                    itemBuilder: (ctx, i) {
                      final doc = documents[i];
                      final id = doc['id'] as int;
                      final selected = selectedDocIds.contains(id);
                      return Card(
                        elevation: selected ? 2 : 0,
                        color: selected
                            ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                            : colorScheme.surface,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.only(left: 4, right: 4),
                          leading: Checkbox(
                            value: selected,
                            onChanged: (val) => setState(() {
                              if (val == true) {
                                selectedDocIds.add(id);
                              } else {
                                selectedDocIds.remove(id);
                              }
                            }),
                          ),
                          title: Text(
                            doc['filename'],
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                          trailing: IconButton(
                            tooltip: 'Delete PDF',
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Colors.redAccent,
                            ),
                            onPressed: () => _deleteDocOptimistic(i),
                          ),
                          onTap: () => setState(() {
                            if (selected) {
                              selectedDocIds.remove(id);
                            } else {
                              selectedDocIds.add(id);
                            }
                          }),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebTab(int index, IconData icon, String label) {
    final selected = _currentIndex == index;
    final color = selected
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: () => setState(() => _currentIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? color : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatTab() {
    return Column(
      children: [
        if (documents.isEmpty)
          MaterialBanner(
            content: const Text(
              'Upload a PDF in the Sources panel first to ask AI questions from your notes!',
            ),
            actions: [
              TextButton(
                onPressed: _pickAndUploadPdf,
                child: const Text('Upload PDF'),
              ),
            ],
          ),
        Expanded(
          child: messages.isEmpty
              ? const Center(
                  child: Text('Ask any question from your uploaded notes!'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (ctx, i) {
                    final m = messages[i];
                    final isUser = m['role'] == 'user';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: isUser
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isUser) ...[
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: Colors.deepPurple.withValues(alpha: 0.12),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.asset(
                                  'assets/images/logo.png',
                                  width: 24,
                                  height: 24,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              constraints: const BoxConstraints(maxWidth: 620),
                              decoration: BoxDecoration(
                                color: isUser
                                    ? Colors.indigo
                                    : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: SelectableText(
                                m['content'] ?? '',
                                style: TextStyle(
                                  color: isUser ? Colors.white : null,
                                ),
                              ),
                            ),
                          ),
                          if (isUser) ...[
                            const SizedBox(width: 8),
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: const Color(0xFF4F46E5),
                              child: Text(
                                userInitial,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (sendingChat) const LinearProgressIndicator(),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              IconButton.filledTonal(
                tooltip: isListening ? 'Stop Listening' : 'Voice Question',
                icon: Icon(
                  isListening ? Icons.mic : Icons.mic_none,
                  color: isListening ? Colors.red : null,
                ),
                onPressed: _toggleVoice,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _chatController,
                  onSubmitted: (_) => _sendChat(),
                  decoration: const InputDecoration(
                    hintText: 'Ask from your notes (or tap mic)...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                icon: const Icon(Icons.send),
                onPressed: _sendChat,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryTab() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilledButton.icon(
            onPressed: loadingSummary ? null : _generateSummary,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              loadingSummary
                  ? 'Generating...'
                  : (selectedDocIds.isEmpty
                      ? 'Generate Summary (All PDFs)'
                      : 'Generate Summary (${selectedDocIds.length} Selected)'),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: loadingSummary
                ? const Center(child: CircularProgressIndicator())
                : summaryText == null
                    ? const Center(
                        child: Text(
                          'Select PDFs in the Sources sidebar and tap "Generate Summary"!',
                        ),
                      )
                    : SingleChildScrollView(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: SelectableText(summaryText!),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: loadingQuiz ? null : _loadMcqQuiz,
                icon: const Icon(Icons.check_circle_outline),
                label: Text(
                  selectedDocIds.isEmpty
                      ? 'Generate MCQ Quiz (All PDFs)'
                      : 'Generate MCQ Quiz (${selectedDocIds.length} PDFs)',
                ),
              ),
              OutlinedButton.icon(
                onPressed: loadingQuiz ? null : _loadEssayQuestions,
                icon: const Icon(Icons.edit_note),
                label: Text(
                  selectedDocIds.isEmpty
                      ? 'Short-Answer / Essay (All PDFs)'
                      : 'Short-Answer / Essay (${selectedDocIds.length} PDFs)',
                ),
              ),
            ],
          ),
          if (pastScores.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: pastScores.reversed.take(5).map((s) {
                return Chip(
                  avatar: const Icon(Icons.star, size: 16, color: Colors.amber),
                  label: Text(
                    '${s['quiz_type'].toString().toUpperCase()}: ${s['score']}/${s['total']}',
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 20),
          if (loadingQuiz) const Center(child: CircularProgressIndicator()),
          if (mcqQuestions.isNotEmpty) ...[
            const Text(
              'MCQ Quiz',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...List.generate(mcqQuestions.length, (i) {
              final q = mcqQuestions[i];
              final options = List<String>.from(q['options'] ?? []);
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}. ${q['question']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      ...options.map((opt) {
                        final selected = selectedMcqAnswers[i] == opt;
                        final isCorrect = opt == q['correct_answer'];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: mcqSubmitted
                                ? (isCorrect
                                    ? Colors.green
                                    : (selected ? Colors.red : null))
                                : null,
                          ),
                          title: Text(opt),
                          onTap: mcqSubmitted
                              ? null
                              : () =>
                                  setState(() => selectedMcqAnswers[i] = opt),
                        );
                      }),
                      if (mcqSubmitted)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Answer: ${q['correct_answer']} — ${q['explanation']}',
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
            if (!mcqSubmitted)
              FilledButton(
                onPressed: _submitMcqQuiz,
                child: const Text('Submit & Save Score'),
              ),
          ],
          if (essayQuestions.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Short-Answer & Essay Practice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ...List.generate(essayQuestions.length, (i) {
              final q = essayQuestions[i];
              final grade = essayGrades[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}. ${q['question']}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: essayControllers[i],
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Write your answer here...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FilledButton.tonal(
                        onPressed: () => _gradeEssay(i),
                        child: const Text('Check & Grade with AI'),
                      ),
                      if (grade != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Score: ${grade['score']}/10',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.indigo,
                          ),
                        ),
                        Text(grade['feedback'] ?? ''),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
