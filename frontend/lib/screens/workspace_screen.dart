import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../services/api_service.dart';
import '../widgets/formatted_text.dart';
import '../widgets/progress_ring.dart';

class WorkspaceScreen extends StatefulWidget {
  final int subjectId;
  final String subjectName;
  final bool isDark;
  final VoidCallback? onToggleTheme;
  final int initialTab;

  const WorkspaceScreen({
    super.key,
    required this.subjectId,
    required this.subjectName,
    this.isDark = false,
    this.onToggleTheme,
    this.initialTab = 0,
  });

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _chatScrollController = ScrollController();
  late int _currentIndex;

  // Documents & Chat state
  List<dynamic> documents = [];
  Set<int> selectedDocIds = {}; // Empty = All PDFs selected
  List<dynamic> messages = [];
  String userInitial = 'U';
  String userName = 'Learner';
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
  int lastMcqScore = 0;
  bool loadingQuiz = false;

  List<dynamic> essayQuestions = [];
  Map<int, TextEditingController> essayControllers = {};
  Map<int, Map<String, dynamic>> essayGrades = {};
  Map<int, bool> gradingEssay = {};
  List<dynamic> pastScores = [];

  static const _quickPrompts = <({IconData icon, Color color, String text})>[
    (
      icon: Icons.lightbulb_rounded,
      color: Color(0xFF7C3AED),
      text: 'Explain the key concepts simply',
    ),
    (
      icon: Icons.quiz_rounded,
      color: Color(0xFF0EA5E9),
      text: 'Give me 5 likely exam questions',
    ),
    (
      icon: Icons.bolt_rounded,
      color: Color(0xFF10B981),
      text: 'Summarize the main formulas & definitions',
    ),
    (
      icon: Icons.calendar_today_rounded,
      color: Color(0xFFF59E0B),
      text: 'Create a quick revision study plan',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    _loadInitialData();
  }

  @override
  void dispose() {
    _chatController.dispose();
    _chatScrollController.dispose();
    for (final c in essayControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final initial = await ApiService.getUserInitial();
    final name = await ApiService.getUserDisplayName();
    final docs = await ApiService.getDocuments(widget.subjectId);
    final msgs = await ApiService.getMessages(widget.subjectId);
    final scores = await ApiService.getScores(widget.subjectId);
    if (!mounted) return;
    setState(() {
      userInitial = initial;
      userName = name;
      documents = docs;
      messages = msgs;
      pastScores = scores;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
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

  Future<void> _sendChat({String? overrideQuestion}) async {
    final q = (overrideQuestion ?? _chatController.text).trim();
    if (q.isEmpty || sendingChat) return;

    if (overrideQuestion == null) _chatController.clear();
    setState(() {
      messages.add({'role': 'user', 'content': q});
      sendingChat = true;
    });
    _scrollToBottom();

    try {
      final reply = await ApiService.sendMessage(
        widget.subjectId,
        q,
        documentIds: _activeDocIds,
      );
      if (!mounted) return;
      if (reply != null) {
        setState(() => messages.add(reply));
        _scrollToBottom();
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
      lastMcqScore = 0;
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
    setState(() {
      mcqSubmitted = true;
      lastMcqScore = score;
    });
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
      gradingEssay.clear();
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
    setState(() => gradingEssay[index] = true);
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
    } finally {
      if (mounted) setState(() => gradingEssay[index] = false);
    }
  }

  Future<void> _confirmClearChat() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Clear Chat History?'),
        content: Text(
          'Clear all AI chat messages in "${widget.subjectName}"? Your PDFs and quiz scores will stay safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final prev = List<dynamic>.from(messages);
    setState(() => messages = []);
    final ok = await ApiService.clearMessages(widget.subjectId);
    if (!mounted) return;
    if (!ok) {
      setState(() => messages = prev);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not clear chat.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _confirmClearSubjectScores() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('Clear Subject Scores?'),
        content: Text(
          'Clear all saved quiz scores for "${widget.subjectName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final prev = List<dynamic>.from(pastScores);
    setState(() => pastScores = []);
    final ok = await ApiService.clearSubjectScores(widget.subjectId);
    if (!mounted) return;
    if (!ok) {
      setState(() => pastScores = prev);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not clear scores.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 880;
    final isMobile = width < 700;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final pages = [
      _buildChatTab(isDark),
      _buildSummaryTab(isDark),
      _buildPracticeTab(isDark),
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
              width: 315,
              child: SafeArea(child: _buildSourcesPanel(isDrawer: true)),
            ),
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF5B4FE9).withValues(
                  alpha: isDark ? 0.25 : 0.12,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.auto_stories_rounded,
                size: 18,
                color: Color(0xFF5B4FE9),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.subjectName,
                style: const TextStyle(fontWeight: FontWeight.w800),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (!isWide)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilledButton.tonalIcon(
                onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
                icon: const Icon(Icons.folder_copy_rounded, size: 17),
                label: Text(
                  activeSourceLabel,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          if (widget.onToggleTheme != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton.filledTonal(
                tooltip: isDark ? 'Light Mode' : 'Dark Mode',
                icon: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  size: 19,
                ),
                onPressed: widget.onToggleTheme,
              ),
            ),
        ],
        bottom: isMobile
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(54),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildWebTab(0, Icons.auto_awesome_rounded, 'AI Tutor'),
                      const SizedBox(width: 8),
                      _buildWebTab(1, Icons.summarize_rounded, 'Summary'),
                      const SizedBox(width: 8),
                      _buildWebTab(2, Icons.quiz_rounded, 'Practice & Quiz'),
                    ],
                  ),
                ),
              ),
      ),
      body: isWide
          ? Row(
              children: [
                SizedBox(
                  width: 305,
                  child: _buildSourcesPanel(isDrawer: false),
                ),
                VerticalDivider(
                  width: 1,
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.25),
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
                  icon: Icon(Icons.auto_awesome_outlined),
                  selectedIcon: Icon(Icons.auto_awesome_rounded),
                  label: 'AI Tutor',
                ),
                NavigationDestination(
                  icon: Icon(Icons.summarize_outlined),
                  selectedIcon: Icon(Icons.summarize_rounded),
                  label: 'Summary',
                ),
                NavigationDestination(
                  icon: Icon(Icons.quiz_outlined),
                  selectedIcon: Icon(Icons.quiz_rounded),
                  label: 'Practice',
                ),
              ],
            )
          : null,
    );
  }

  Widget _buildSourcesPanel({required bool isDrawer}) {
    final isAll = selectedDocIds.isEmpty;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      color: isDark ? const Color(0xFF101528) : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF5B4FE9).withValues(
                      alpha: isDark ? 0.22 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.folder_copy_rounded,
                    color: Color(0xFF5B4FE9),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sources (${documents.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (isDrawer)
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF5B4FE9),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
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
                  : const Icon(Icons.upload_file_rounded, size: 18),
              label: Text(
                uploadingPdf ? 'Extracting text...' : 'Upload PDF(s)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (documents.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: isAll
                        ? const Color(0xFF5B4FE9).withValues(alpha: 0.4)
                        : Colors.transparent,
                  ),
                ),
                tileColor: isAll
                    ? const Color(0xFF5B4FE9).withValues(
                        alpha: isDark ? 0.22 : 0.10,
                      )
                    : null,
                leading: Checkbox(
                  value: isAll,
                  activeColor: const Color(0xFF5B4FE9),
                  onChanged: (_) => setState(() => selectedDocIds.clear()),
                ),
                title: const Text(
                  'All PDFs',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                subtitle: Text(
                  isAll
                      ? 'Using all ${documents.length} PDF(s)'
                      : '${selectedDocIds.length} of ${documents.length} selected',
                  style: const TextStyle(fontSize: 11.5),
                ),
                onTap: () => setState(() => selectedDocIds.clear()),
              ),
            ),
          const Divider(height: 18),
          Expanded(
            child: documents.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(
                              'assets/images/study_books_3d.jpg',
                              height: 92,
                              width: 92,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No PDFs uploaded yet',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Upload lecture notes or past papers to chat, summarize & quiz.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: documents.length,
                    itemBuilder: (ctx, i) {
                      final doc = documents[i];
                      final id = doc['id'] as int;
                      final selected = selectedDocIds.contains(id);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFF5B4FE9).withValues(
                                  alpha: isDark ? 0.20 : 0.08,
                                )
                              : (isDark
                                  ? const Color(0xFF151B30)
                                  : const Color(0xFFF8F7FF)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF5B4FE9).withValues(alpha: 0.45)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : const Color(0xFF5B4FE9)
                                        .withValues(alpha: 0.08)),
                          ),
                        ),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.only(left: 4, right: 4),
                          leading: Checkbox(
                            value: selected,
                            activeColor: const Color(0xFF5B4FE9),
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
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: 'Delete PDF',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => setState(() => _currentIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF5B4FE9)
              : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected
                ? Colors.transparent
                : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFF5B4FE9).withValues(alpha: 0.14)),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 17,
              color: selected
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                color: selected
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatTab(bool isDark) {
    return Column(
      children: [
        if (documents.isEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF5B4FE9).withValues(
                alpha: isDark ? 0.20 : 0.09,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF5B4FE9).withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: Color(0xFF5B4FE9),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Upload a lecture PDF in Sources first to unlock scoped AI answers!',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
                TextButton(
                  onPressed: _pickAndUploadPdf,
                  child: const Text(
                    'Upload PDF',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        if (messages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _confirmClearChat,
                  icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                  label: const Text(
                    'Clear Chat',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: messages.isEmpty
              ? _buildAiTutorWelcome(isDark)
              : ListView.builder(
                  controller: _chatScrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (ctx, i) {
                    final m = messages[i];
                    final isUser = m['role'] == 'user';
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        mainAxisAlignment: isUser
                            ? MainAxisAlignment.end
                            : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isUser) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset(
                                'assets/images/ai_tutor_mascot.jpg',
                                width: 34,
                                height: 34,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              constraints: const BoxConstraints(maxWidth: 640),
                              decoration: BoxDecoration(
                                gradient: isUser
                                    ? const LinearGradient(
                                        colors: [
                                          Color(0xFF4F46E5),
                                          Color(0xFF7C3AED),
                                        ],
                                      )
                                    : null,
                                color: isUser
                                    ? null
                                    : (isDark
                                        ? const Color(0xFF151B30)
                                        : Colors.white),
                                border: isUser
                                    ? null
                                    : Border.all(
                                        color: isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.08)
                                            : const Color(0xFF5B4FE9)
                                                .withValues(alpha: 0.12),
                                      ),
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(18),
                                  topRight: const Radius.circular(18),
                                  bottomLeft: Radius.circular(isUser ? 18 : 4),
                                  bottomRight: Radius.circular(isUser ? 4 : 18),
                                ),
                              ),
                              child: isUser
                                  ? SelectableText(
                                      m['content'] ?? '',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        height: 1.45,
                                      ),
                                    )
                                  : FormattedStudyText(
                                      text: m['content'] ?? '',
                                    ),
                            ),
                          ),
                          if (isUser) ...[
                            const SizedBox(width: 10),
                            Container(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF5B4FE9),
                                    Color(0xFF0EA5E9),
                                  ],
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 17,
                                backgroundColor: Colors.transparent,
                                child: Text(
                                  userInitial,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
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
        if (sendingChat)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: LinearProgressIndicator(minHeight: 3),
          ),
        // Modern Pill Chat Input Bar
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _toggleVoice,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: isListening
                        ? Colors.redAccent
                        : (isDark
                            ? const Color(0xFF1E2440)
                            : const Color(0xFF5B4FE9).withValues(alpha: 0.12)),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                    size: 21,
                    color: isListening
                        ? Colors.white
                        : const Color(0xFF5B4FE9),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _chatController,
                  onSubmitted: (_) => _sendChat(),
                  decoration: InputDecoration(
                    hintText: isListening
                        ? 'Listening... speak your question'
                        : 'Ask your AI Tutor anything...',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: sendingChat ? null : () => _sendChat(),
                child: Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.send_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAiTutorWelcome(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          // Cute 3D Mascot + Greeting Bubble (like Reference Image 2!)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF5B4FE9), Color(0xFF0EA5E9)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF5B4FE9).withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    'assets/images/ai_tutor_mascot.jpg',
                    width: 96,
                    height: 96,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 320),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF151B30) : Colors.white,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(20),
                      topRight: Radius.circular(20),
                      bottomRight: Radius.circular(20),
                      bottomLeft: Radius.circular(4),
                    ),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFF5B4FE9).withValues(alpha: 0.14),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hi $userName! 👋',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "I'm your AI Tutor for ${widget.subjectName}. Tap a quick prompt below or ask anything from your PDFs!",
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: _quickPrompts.map((p) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _sendChat(overrideQuestion: p.text),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: p.color.withValues(
                                alpha: isDark ? 0.22 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(p.icon, color: p.color, size: 19),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              p.text,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTab(bool isDark) {
    final scopeLabel = selectedDocIds.isEmpty
        ? 'All PDFs (${documents.length})'
        : '${selectedDocIds.length} Selected PDF(s)';

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 3D Study Books Summary Hero Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF1E1B4B), Color(0xFF312E81)]
                    : const [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    'assets/images/study_books_3d.jpg',
                    width: 74,
                    height: 74,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'AI Exam Revision Summary',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Scope: $scopeLabel',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF4F46E5),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: loadingSummary ? null : _generateSummary,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                        label: Text(
                          loadingSummary
                              ? 'Generating Notes...'
                              : 'Generate Summary',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: loadingSummary
                ? const Center(child: CircularProgressIndicator())
                : summaryText == null
                    ? Center(
                        child: Text(
                          'Select PDFs in Sources and tap "Generate Summary" for crisp exam notes!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Revision Notes',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: summaryText!),
                                        );
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text('Summary copied!'),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.copy_rounded,
                                          size: 16),
                                      label: const Text('Copy'),
                                    ),
                                  ],
                                ),
                                const Divider(),
                                const SizedBox(height: 6),
                                FormattedStudyText(
                                  text: summaryText!,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeTab(bool isDark) {
    final scopeSuffix = selectedDocIds.isEmpty
        ? 'All PDFs'
        : '${selectedDocIds.length} PDFs';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Action Mode Cards
          Row(
            children: [
              Expanded(
                child: _buildPracticeActionCard(
                  icon: Icons.check_circle_rounded,
                  title: 'MCQ Quiz',
                  subtitle: 'Auto-graded ($scopeSuffix)',
                  color: const Color(0xFF5B4FE9),
                  isDark: isDark,
                  onTap: loadingQuiz ? null : _loadMcqQuiz,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildPracticeActionCard(
                  icon: Icons.edit_note_rounded,
                  title: 'Essay Practice',
                  subtitle: 'AI grading ($scopeSuffix)',
                  color: const Color(0xFF0EA5E9),
                  isDark: isDark,
                  onTap: loadingQuiz ? null : _loadEssayQuestions,
                ),
              ),
            ],
          ),
          if (pastScores.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recent Scores',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _confirmClearSubjectScores,
                  icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                  label: const Text('Clear', style: TextStyle(fontSize: 12.5)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: pastScores.reversed.take(5).map((s) {
                return Chip(
                  avatar: const Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: Color(0xFFF59E0B),
                  ),
                  label: Text(
                    '${s['quiz_type'].toString().toUpperCase()}: ${s['score']}/${s['total']}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 20),
          if (loadingQuiz)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (mcqSubmitted && mcqQuestions.isNotEmpty) ...[
            Card(
              margin: const EdgeInsets.only(bottom: 18),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    MasteryProgressRing(
                      progress: mcqQuestions.isEmpty
                          ? 0
                          : lastMcqScore / mcqQuestions.length,
                      size: 112,
                      strokeWidth: 10,
                      label: 'Score',
                      icon: null,
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lastMcqScore / mcqQuestions.length >= 0.7
                                ? 'Awesome Work! 🎉'
                                : 'Good Effort! Keep Going 💪',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'You scored $lastMcqScore out of ${mcqQuestions.length}. Review the explanations below!',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (mcqQuestions.isNotEmpty) ...[
            const Text(
              'MCQ Quiz',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            ...List.generate(mcqQuestions.length, (i) {
              final q = mcqQuestions[i];
              final options = List<String>.from(q['options'] ?? []);
              return Card(
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}. ${q['question']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...options.map((opt) {
                        final selected = selectedMcqAnswers[i] == opt;
                        final isCorrect = opt == q['correct_answer'];
                        Color? tileColor;
                        if (mcqSubmitted) {
                          if (isCorrect) {
                            tileColor = Colors.green.withValues(alpha: 0.14);
                          } else if (selected) {
                            tileColor = Colors.red.withValues(alpha: 0.14);
                          }
                        } else if (selected) {
                          tileColor = const Color(0xFF5B4FE9)
                              .withValues(alpha: isDark ? 0.24 : 0.10);
                        }
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(
                            color: tileColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            leading: Icon(
                              selected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: mcqSubmitted
                                  ? (isCorrect
                                      ? Colors.green
                                      : (selected ? Colors.red : null))
                                  : (selected ? const Color(0xFF5B4FE9) : null),
                            ),
                            title: Text(opt),
                            onTap: mcqSubmitted
                                ? null
                                : () => setState(
                                    () => selectedMcqAnswers[i] = opt),
                          ),
                        );
                      }),
                      if (mcqSubmitted)
                        Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Answer: ${q['correct_answer']} — ${q['explanation']}',
                            style: const TextStyle(
                              color: Colors.green,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
            if (!mcqSubmitted)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF5B4FE9),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _submitMcqQuiz,
                icon: const Icon(Icons.check_rounded),
                label: const Text(
                  'Submit & Save Score',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
          if (essayQuestions.isNotEmpty) ...[
            const SizedBox(height: 22),
            const Text(
              'Short-Answer & Essay Practice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            ...List.generate(essayQuestions.length, (i) {
              final q = essayQuestions[i];
              final grade = essayGrades[i];
              final isGrading = gradingEssay[i] == true;
              return Card(
                margin: const EdgeInsets.only(bottom: 14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}. ${q['question']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: essayControllers[i],
                        maxLines: 4,
                        decoration: const InputDecoration(
                          hintText: 'Write your answer here...',
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: isGrading ? null : () => _gradeEssay(i),
                        icon: isGrading
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_awesome_rounded, size: 17),
                        label: Text(
                          isGrading ? 'Grading...' : 'Check & Grade with AI',
                        ),
                      ),
                      if (grade != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFF5B4FE9).withValues(
                              alpha: isDark ? 0.18 : 0.08,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF5B4FE9),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'AI Score: ${grade['score']}/10',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                grade['feedback'] ?? '',
                                style: const TextStyle(height: 1.4),
                              ),
                            ],
                          ),
                        ),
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

  Widget _buildPracticeActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool isDark,
    required VoidCallback? onTap,
  }) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.24 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
