import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../widgets/progress_ring.dart';
import 'workspace_screen.dart';

class HomeScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _navIndex = 0; // 0 = Home Dashboard, 1 = My Progress
  List<dynamic> subjects = [];
  Map<int, List<dynamic>> subjectScores = {};
  bool isLoading = true;
  String userInitial = 'U';
  String userName = 'Learner';
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  late AnimationController _animController;

  static const _subjectPalette = <Color>[
    Color(0xFF5B4FE9), // Indigo
    Color(0xFF0EA5E9), // Sky
    Color(0xFF8B5CF6), // Violet
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFFEC4899), // Rose
  ];

  static const _subjectIcons = <IconData>[
    Icons.menu_book_rounded,
    Icons.code_rounded,
    Icons.psychology_rounded,
    Icons.science_rounded,
    Icons.calculate_rounded,
    Icons.auto_stories_rounded,
  ];

  static const _dailyTips = <String>[
    'Upload multiple lecture PDFs in one subject and check specific ones in the Sources panel for focused exam summaries.',
    'Use Voice Q&A in AI Chat to explain concepts out loud — active recall boosts retention by up to 50%!',
    'Take a 5-question AI MCQ quiz after each chapter to track your mastery ring across all subjects.',
  ];

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _loadInitial();
  }

  @override
  void dispose() {
    _animController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final initial = await ApiService.getUserInitial();
    final display = await ApiService.getUserDisplayName();
    if (mounted) {
      setState(() {
        userInitial = initial;
        userName = display;
      });
    }
    await _loadSubjectsAndStats();
  }

  Future<void> _loadSubjectsAndStats() async {
    setState(() => isLoading = true);
    final results = await Future.wait([
      ApiService.getSubjects(),
      ApiService.getAllScores(),
    ]);
    if (!mounted) return;
    final list = results[0];
    final allScores = results[1];
    final grouped = <int, List<dynamic>>{};
    for (final sc in allScores) {
      final sid = sc['subject_id'] as int?;
      if (sid != null) {
        grouped.putIfAbsent(sid, () => []).add(sc);
      }
    }
    setState(() {
      subjects = list;
      subjectScores = grouped;
      isLoading = false;
    });
  }

  Future<void> _confirmClearAllProgress() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.refresh_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Clear Quiz Progress?'),
          ],
        ),
        content: const Text(
          'This will clear all saved MCQ & Essay scores and reset Avg Mastery & Quizzes to 0. Your subjects, PDFs, and chats will stay safe.',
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

    final prevScores = Map<int, List<dynamic>>.from(subjectScores);
    setState(() => subjectScores = {});
    final ok = await ApiService.clearAllScores();
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quiz progress cleared!')),
      );
    } else {
      setState(() => subjectScores = prevScores);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not clear progress. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _greetingText() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  double _subjectMastery(int subjectId) {
    final scores = subjectScores[subjectId] ?? [];
    if (scores.isEmpty) return 0;
    double sum = 0;
    int valid = 0;
    for (final sc in scores) {
      final total = (sc['total'] as num?)?.toDouble() ?? 0;
      final score = (sc['score'] as num?)?.toDouble() ?? 0;
      if (total > 0) {
        sum += (score / total).clamp(0.0, 1.0);
        valid++;
      }
    }
    return valid == 0 ? 0 : sum / valid;
  }

  int get _totalQuizzes =>
      subjectScores.values.fold<int>(0, (sum, list) => sum + list.length);

  double get _overallMastery {
    double sum = 0;
    int count = 0;
    for (final list in subjectScores.values) {
      for (final sc in list) {
        final total = (sc['total'] as num?)?.toDouble() ?? 0;
        final score = (sc['score'] as num?)?.toDouble() ?? 0;
        if (total > 0) {
          sum += (score / total).clamp(0.0, 1.0);
          count++;
        }
      }
    }
    return count == 0 ? 0 : sum / count;
  }

  int get _bestScorePct {
    double best = 0;
    for (final list in subjectScores.values) {
      for (final sc in list) {
        final total = (sc['total'] as num?)?.toDouble() ?? 0;
        final score = (sc['score'] as num?)?.toDouble() ?? 0;
        if (total > 0) {
          final ratio = (score / total).clamp(0.0, 1.0);
          if (ratio > best) best = ratio;
        }
      }
    }
    return (best * 100).round();
  }

  Future<void> _openWorkspace(
    Map<String, dynamic> subject, {
    int initialTab = 0,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WorkspaceScreen(
          subjectId: subject['id'],
          subjectName: subject['name'],
          isDark: widget.isDark,
          onToggleTheme: widget.onToggleTheme,
          initialTab: initialTab,
        ),
      ),
    );
    if (mounted) {
      _loadSubjectsAndStats();
    }
  }

  Future<void> _showAddDialog() async {
    final controller = TextEditingController();
    bool isSaving = false;
    final created = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Row(
            children: [
              Icon(Icons.auto_awesome, color: Color(0xFF5B4FE9)),
              SizedBox(width: 8),
              Text('New Study Subject'),
            ],
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            enabled: !isSaving,
            onSubmitted: (_) async {
              final name = controller.text.trim();
              if (name.isEmpty || isSaving) return;
              setDialogState(() => isSaving = true);
              final sub = await ApiService.createSubject(name);
              if (ctx.mounted) Navigator.pop(ctx, sub);
            },
            decoration: const InputDecoration(
              hintText: 'e.g. DBMS, Software QA, Data Structures',
              prefixIcon: Icon(Icons.menu_book_rounded),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx, null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF5B4FE9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      final name = controller.text.trim();
                      if (name.isEmpty) return;
                      setDialogState(() => isSaving = true);
                      final sub = await ApiService.createSubject(name);
                      if (ctx.mounted) Navigator.pop(ctx, sub);
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Create', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
    if (created != null && mounted) {
      setState(() => subjects.add(created));
    }
  }

  Future<void> _deleteSubjectOptimistic(Map<String, dynamic> subject) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text('Delete Subject?'),
          ],
        ),
        content: Text(
          'Delete "${subject['name']}"? All uploaded PDFs, AI chats, and quiz scores inside this subject will be permanently removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final idx = subjects.indexWhere((s) => s['id'] == subject['id']);
    if (idx == -1) return;
    final prevScores = subjectScores[subject['id']];
    setState(() {
      subjects.removeAt(idx);
      subjectScores.remove(subject['id']);
    });
    final ok = await ApiService.deleteSubject(subject['id']);
    if (!ok && mounted) {
      setState(() {
        subjects.insert(idx, subject);
        if (prevScores != null) subjectScores[subject['id']] = prevScores;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete subject. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 720;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset('assets/images/logo.png', height: 34, width: 34),
            ),
            const SizedBox(width: 10),
            const Text(
              'StudyMate AI',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
            if (!isMobile) ...[
              const SizedBox(width: 28),
              _buildNavPill(0, Icons.grid_view_rounded, 'Dashboard'),
              const SizedBox(width: 8),
              _buildNavPill(1, Icons.insights_rounded, 'My Progress'),
            ],
          ],
        ),
        actions: [
          IconButton.filledTonal(
            tooltip: widget.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            icon: Icon(
              widget.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 20,
            ),
            onPressed: widget.onToggleTheme,
          ),
          const SizedBox(width: 6),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [Color(0xFF5B4FE9), Color(0xFF0EA5E9)],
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
                  fontSize: 14,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              await ApiService.logout();
              widget.onLogout();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF5B4FE9),
        foregroundColor: Colors.white,
        onPressed: _showAddDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'New Subject',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      bottomNavigationBar: isMobile
          ? NavigationBar(
              selectedIndex: _navIndex,
              onDestinationSelected: (i) => setState(() => _navIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  selectedIcon: Icon(Icons.insights_rounded),
                  label: 'Progress',
                ),
              ],
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _loadSubjectsAndStats,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: IndexedStack(
              index: _navIndex,
              children: [
                _buildDashboardTab(width),
                _buildProgressTab(width),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavPill(int idx, IconData icon, String label) {
    final active = _navIndex == idx;
    final isDark = widget.isDark;
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => setState(() => _navIndex = idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFF5B4FE9)
              : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: active
                ? Colors.transparent
                : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFF5B4FE9).withValues(alpha: 0.14)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardTab(double width) {
    final isDark = widget.isDark;
    final columns = width > 920 ? 3 : (width > 600 ? 2 : 1);
    final filtered = _searchQuery.isEmpty
        ? subjects
        : subjects
            .where((s) => (s['name'] ?? '')
                .toString()
                .toLowerCase()
                .contains(_searchQuery.toLowerCase()))
            .toList();
    final dailyTip = _dailyTips[DateTime.now().day % _dailyTips.length];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      children: [
        // Greeting + Search Row
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_greetingText()}, $userName 👋',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'What do you want to master today?',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (width >= 760)
              SizedBox(
                width: 280,
                child: _buildSearchField(),
              ),
          ],
        ),
        if (width < 760) ...[
          const SizedBox(height: 14),
          _buildSearchField(),
        ],
        const SizedBox(height: 20),

        // 3D Floating AI Tutor Hero Banner
        AnimatedBuilder(
          animation: _animController,
          builder: (context, child) {
            final v = _animController.value;
            return Transform.translate(
              offset: Offset(0, -5 * v),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateX((v - 0.5) * 0.03),
                child: child,
              ),
            );
          },
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.all(width < 520 ? 18 : 26),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [
                        Color(0xFF312E81),
                        Color(0xFF4C1D95),
                        Color(0xFF1E3A8A),
                      ]
                    : const [
                        Color(0xFF4F46E5),
                        Color(0xFF7C3AED),
                        Color(0xFF0EA5E9),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF5B4FE9).withValues(
                    alpha: isDark ? 0.35 : 0.28,
                  ),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              size: 14,
                              color: Colors.amberAccent,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'AI Learning Assistant',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Your personal AI tutor is ready',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: width < 520 ? 20 : 25,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Upload lecture PDFs, ask by voice or text, generate exam summaries, MCQs & AI-graded essays.',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF4F46E5),
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: subjects.isNotEmpty
                                ? () => _openWorkspace(subjects.first)
                                : _showAddDialog,
                            icon: Icon(
                              subjects.isNotEmpty
                                  ? Icons.chat_bubble_rounded
                                  : Icons.add_rounded,
                              size: 17,
                            ),
                            label: Text(
                              subjects.isNotEmpty
                                  ? 'Chat with AI'
                                  : 'Create First Subject',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.45),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () => setState(() => _navIndex = 1),
                            icon: const Icon(Icons.insights_rounded, size: 17),
                            label: const Text(
                              'My Progress',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.28),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/images/ai_tutor_mascot.jpg',
                      height: width < 520 ? 104 : 148,
                      width: width < 520 ? 104 : 148,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Quick Stats Strip (3 Pastel / Luminous Glass Cards)
        if (_totalQuizzes > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _confirmClearAllProgress,
                  icon: const Icon(Icons.delete_sweep_rounded, size: 16),
                  label: const Text(
                    'Clear Stats',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: _buildStatCard(
                icon: Icons.folder_copy_rounded,
                label: 'Subjects',
                value: '${subjects.length}',
                accent: const Color(0xFF5B4FE9),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                icon: Icons.track_changes_rounded,
                label: 'Avg Mastery',
                value: '${(_overallMastery * 100).round()}%',
                accent: const Color(0xFF0EA5E9),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildStatCard(
                icon: Icons.emoji_events_rounded,
                label: 'Quizzes',
                value: '$_totalQuizzes',
                accent: const Color(0xFF10B981),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // My Subjects Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'My Study Subjects',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            Text(
              '${filtered.length} workspace${filtered.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Subjects Grid or Empty State
        if (isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/images/study_books_3d.jpg',
                      height: 110,
                      width: 110,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    subjects.isEmpty
                        ? 'No subjects yet!'
                        : 'No matching subjects found',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subjects.isEmpty
                        ? 'Create your first subject workspace to upload PDFs and start studying with AI.'
                        : 'Try another search keyword.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 128,
            ),
            itemCount: filtered.length,
            itemBuilder: (ctx, i) {
              final s = filtered[i];
              final id = s['id'] as int;
              final color = _subjectPalette[id % _subjectPalette.length];
              final icon = _subjectIcons[id % _subjectIcons.length];
              final mastery = _subjectMastery(id);
              final quizCount = (subjectScores[id] ?? []).length;

              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _openWorkspace(s),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: color.withValues(
                                  alpha: isDark ? 0.22 : 0.12,
                                ),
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
                                    s['name'],
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    quizCount > 0
                                        ? '$quizCount quiz${quizCount == 1 ? '' : 'zes'} • ${(mastery * 100).round()}% mastery'
                                        : 'AI Chat • Summaries • Quiz',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Delete subject',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: Colors.redAccent.withValues(alpha: 0.8),
                              ),
                              onPressed: () => _deleteSubjectOptimistic(s),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: quizCount > 0 ? mastery : 0.08,
                                  minHeight: 6,
                                  backgroundColor: color.withValues(
                                    alpha: isDark ? 0.16 : 0.12,
                                  ),
                                  valueColor: AlwaysStoppedAnimation(color),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 13,
                              color: color,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 20),

        // StudyMate AI Daily Tip Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/images/ai_tutor_mascot.jpg',
                    height: 52,
                    width: 52,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.tips_and_updates_rounded,
                            size: 15,
                            color: Color(0xFFF59E0B),
                          ),
                          SizedBox(width: 5),
                          Text(
                            'StudyMate AI Tip',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dailyTip,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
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
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      onChanged: (v) => setState(() => _searchQuery = v.trim()),
      decoration: InputDecoration(
        hintText: 'Search your subjects...',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
      ),
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color accent,
  }) {
    final isDark = widget.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: isDark
            ? accent.withValues(alpha: 0.14)
            : accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.28 : 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressTab(double width) {
    final isDark = widget.isDark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'My Study Progress',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            if (_totalQuizzes > 0)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                onPressed: _confirmClearAllProgress,
                icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                label: const Text(
                  'Reset Progress',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Live mastery scores tracked across your AI MCQ & Essay practice sessions',
          style: TextStyle(
            fontSize: 13.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),

        // Circular Mastery Overview Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                MasteryProgressRing(
                  progress: _overallMastery,
                  size: 176,
                  strokeWidth: 15,
                  label: 'Quiz Mastery',
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatCard(
                        icon: Icons.menu_book_rounded,
                        label: 'Subjects',
                        value: '${subjects.length}',
                        accent: const Color(0xFF5B4FE9),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildStatCard(
                        icon: Icons.quiz_rounded,
                        label: 'Quizzes',
                        value: '$_totalQuizzes',
                        accent: const Color(0xFF8B5CF6),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildStatCard(
                        icon: Icons.star_rounded,
                        label: 'Best Score',
                        value: '$_bestScorePct%',
                        accent: const Color(0xFFF59E0B),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        Text(
          'Subject Breakdown',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 10),

        if (subjects.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.asset(
                      'assets/images/study_books_3d.jpg',
                      height: 82,
                      width: 82,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Text(
                      'Create a subject and complete an AI quiz to watch your progress chart grow!',
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...subjects.map((s) {
            final id = s['id'] as int;
            final color = _subjectPalette[id % _subjectPalette.length];
            final icon = _subjectIcons[id % _subjectIcons.length];
            final mastery = _subjectMastery(id);
            final scores = subjectScores[id] ?? [];

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _openWorkspace(s, initialTab: 2),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: isDark ? 0.22 : 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(icon, color: color, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    s['name'],
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  scores.isEmpty
                                      ? 'No quizzes yet'
                                      : '${(mastery * 100).round()}%',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: scores.isEmpty ? null : color,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: scores.isEmpty ? 0.04 : mastery,
                                minHeight: 7,
                                backgroundColor: color.withValues(
                                  alpha: isDark ? 0.16 : 0.12,
                                ),
                                valueColor: AlwaysStoppedAnimation(color),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              scores.isEmpty
                                  ? 'Tap to start a practice quiz →'
                                  : '${scores.length} completed session${scores.length == 1 ? '' : 's'} • Tap to practice',
                              style: TextStyle(
                                fontSize: 12,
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
            );
          }),
      ],
    );
  }
}
