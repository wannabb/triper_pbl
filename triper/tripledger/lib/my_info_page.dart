import 'package:flutter/material.dart';

import 'api/api.dart';

class MyInfoPage extends StatefulWidget {
  const MyInfoPage({super.key});

  @override
  State<MyInfoPage> createState() => _MyInfoPageState();
}

class _MyInfoPageState extends State<MyInfoPage> {
  static const Color primary = Color(0xFF3478EF);
  static const Color background = Color(0xFFF7F9FD);
  static const Color textColor = Color(0xFF20242D);
  static const Color mutedColor = Color(0xFF8791A3);
  static const Color cardBorder = Color(0xFFE9EDF5);
  static const Color dangerColor = Color(0xFFE05252);

  bool _busy = false;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _editDisplayName() async {
    if (_busy) return;
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => _EditNameSheet(initialName: AuthApi.displayName),
    );

    if (updated == true && mounted) {
      setState(() {});
      _showMessage('이름이 변경되었습니다.');
    }
  }

  Future<void> _changePassword() async {
    if (_busy) return;
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => const _ChangePasswordSheet(),
    );

    if (changed == true && mounted) {
      _showMessage('비밀번호가 변경되었습니다.');
    }
  }

  Future<void> _logout() async {
    if (_busy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            '로그아웃 하시겠습니까?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          content: const Text(
            '다시 로그인하면 저장된 여행 기록을 계속 확인할 수 있습니다.',
            style: TextStyle(color: mutedColor, fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                '취소',
                style: TextStyle(
                  color: mutedColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                '로그아웃',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await AuthApi.signOut();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      _showMessage(AuthApi.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccount() async {
    if (_busy) return;

    // 1. 카드사 연결 상태 확인
    setState(() => _busy = true);

    try {
      final connection = await CodefApi.getConnectionStatus();

      if (!mounted) return;

      // 2. 카드사가 연결되어 있으면 탈퇴 중단
      if (connection['connected'] == true ||
          connection['registering'] == true) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              '카드사 연동 해제가 필요합니다.',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            content: const Text(
              '회원탈퇴를 진행하려면 먼저 등록된 카드사 연동을 해제해주세요.\n\n'
              '내 정보에서 카드사 연동을 해제한 후 다시 시도해주세요.',
              style: TextStyle(color: mutedColor, fontSize: 13, height: 1.6),
            ),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('확인'),
              ),
            ],
          ),
        );
        return;
      }
    } catch (e) {
      if (!mounted) return;
      _showMessage('카드사 연결 상태를 확인하지 못했습니다. 다시 시도해주세요.');
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }

    if (!mounted) return;

    // 3. 기존 회원탈퇴 확인 절차
    final result = await showDialog<_DeleteConfirmResult>(
      context: context,
      builder: (_) =>
          _DeleteAccountDialog(requirePassword: AuthApi.isPasswordUser),
    );

    if (result == null || !result.confirmed || !mounted) return;

    setState(() => _busy = true);

    try {
      await AccountApi.deleteAccount(password: result.password);

      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      _showMessage(AuthApi.errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _cardLoading = true;
  bool _cardConnected = false;
  bool _cardRegistering = false;
  String? _cardOrganization;

  static const Map<String, String> _cardOrganizations = {
    '0301': 'KB국민카드',
    '0302': '현대카드',
    '0303': '삼성카드',
    '0304': 'NH농협카드',
    '0305': 'BC카드',
    '0306': '신한카드',
    '0307': '씨티카드',
    '0309': '우리카드',
    '0311': '롯데카드',
    '0313': '하나카드',
    '0315': '전북카드',
    '0316': '광주카드',
    '0320': '수협카드',
    '0321': '제주카드',
  };

  @override
  void initState() {
    super.initState();
    _loadCardConnection();
  }

  Future<void> _loadCardConnection() async {
    if (mounted) {
      setState(() => _cardLoading = true);
    }

    try {
      final result = await CodefApi.getConnectionStatus();

      if (!mounted) return;

      setState(() {
        _cardConnected = result['connected'] == true;
        _cardRegistering = result['registering'] == true;
        _cardOrganization = result['organization']?.toString();
      });
    } catch (e) {
      if (!mounted) return;
      _showMessage('카드사 연결 상태를 불러오지 못했습니다.');
    } finally {
      if (mounted) {
        setState(() => _cardLoading = false);
      }
    }
  }

  Future<void> _registerCard() async {
    if (_busy || _cardLoading || _cardConnected) return;

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => const _RegisterCardSheet(),
    );

    if (result == null || !mounted) return;

    setState(() => _busy = true);

    try {
      await CodefApi.registerCardAccount(
        organization: result['organization'] as String,
        id: result['id'] as String,
        password: result['password'] as String,
      );

      if (!mounted) return;

      _showMessage('카드사 연동이 완료되었습니다.');
      await _loadCardConnection();
    } catch (e) {
      if (!mounted) return;
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnectCard() async {
    if (_busy || !_cardConnected) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '카드사 연동을 해제할까요?',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          '연동을 해제하면 카드 승인내역을 새로 조회할 수 없습니다.\n'
          '기존에 저장된 지출 기록은 삭제되지 않습니다.',
          style: TextStyle(color: mutedColor, fontSize: 13, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('취소', style: TextStyle(color: mutedColor)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: dangerColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('연동 해제'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);

    try {
      await CodefApi.disconnectCardAccount();

      if (!mounted) return;

      _showMessage('카드사 연동이 해제되었습니다.');
      await _loadCardConnection();
    } catch (e) {
      if (!mounted) return;
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _buildCardSection() {
    final organizationName = _cardOrganizations[_cardOrganization] ?? '등록된 카드사';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.credit_card_rounded, color: primary, size: 22),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  '카드사 연동 관리',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
              ),
              if (_cardConnected)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F7EF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    '연동 완료',
                    style: TextStyle(
                      color: Color(0xFF219653),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_cardLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(
                  color: primary,
                  strokeWidth: 2,
                ),
              ),
            )
          else if (_cardRegistering)
            const Text(
              '카드사 등록이 진행 중입니다.',
              style: TextStyle(color: mutedColor, fontSize: 13),
            )
          else if (_cardConnected) ...[
            Row(
              children: [
                const Icon(
                  Icons.account_balance_rounded,
                  color: mutedColor,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    organizationName,
                    style: const TextStyle(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: _busy ? null : _disconnectCard,
                style: OutlinedButton.styleFrom(
                  foregroundColor: dangerColor,
                  side: const BorderSide(color: Color(0xFFF1DADA)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '연동 해제',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ] else ...[
            const Text(
              '카드사를 연동하면 카드 승인내역을 가져와 '
              '여행 지출을 편리하게 관리할 수 있습니다.',
              style: TextStyle(color: mutedColor, fontSize: 12, height: 1.6),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                onPressed: _busy ? null : _registerCard,
                icon: const Icon(Icons.add_card_rounded, size: 19),
                label: const Text(
                  '카드사 등록하기',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Object?>(
      stream: AuthApi.userChanges,
      builder: (context, _) {
        final displayName = AuthApi.displayName;
        final email = AuthApi.email;
        final isPasswordUser = AuthApi.isPasswordUser;

        return Stack(
          children: [
            Scaffold(
              backgroundColor: background,
              appBar: AppBar(
                title: const Text(
                  '내 정보',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                centerTitle: true,
                backgroundColor: Colors.white,
                surfaceTintColor: Colors.white,
                elevation: 0,
              ),
              body: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const SizedBox(height: 20),
                  Center(
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE7EEFF),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: primary,
                        size: 48,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      email ?? '이메일 정보 없음',
                      style: const TextStyle(fontSize: 13, color: mutedColor),
                    ),
                  ),
                  const SizedBox(height: 35),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      children: [
                        _InfoRow(
                          icon: Icons.person_outline_rounded,
                          title: '이름',
                          value: displayName,
                          onTap: _editDisplayName,
                        ),
                        const Divider(height: 25),
                        _InfoRow(
                          icon: Icons.email_outlined,
                          title: '이메일',
                          value: email ?? '정보 없음',
                        ),
                        const Divider(height: 25),
                        _InfoRow(
                          icon: Icons.login_rounded,
                          title: '로그인 방식',
                          value: AuthApi.loginMethodLabel,
                        ),
                      ],
                    ),
                  ),

                  _buildCardSection(),
                  const SizedBox(height: 18),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),

                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      children: [
                        _ActionRow(
                          icon: Icons.badge_outlined,
                          title: '이름 변경',
                          onTap: _editDisplayName,
                        ),
                        if (isPasswordUser) ...[
                          const Divider(height: 1),
                          _ActionRow(
                            icon: Icons.lock_outline_rounded,
                            title: '비밀번호 변경',
                            onTap: _changePassword,
                          ),
                        ],
                        const Divider(height: 1),
                        _ActionRow(
                          icon: Icons.logout_rounded,
                          title: '로그아웃',
                          onTap: _logout,
                        ),
                        const Divider(height: 1),
                        _ActionRow(
                          icon: Icons.person_off_outlined,
                          title: '회원 탈퇴',
                          color: dangerColor,
                          onTap: _deleteAccount,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
            if (_busy)
              Container(
                color: Colors.black.withValues(alpha: 0.18),
                child: const Center(
                  child: CircularProgressIndicator(color: primary),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      children: [
        Icon(icon, color: const Color(0xFF8791A3), size: 21),
        const SizedBox(width: 13),
        SizedBox(
          width: 85,
          child: Text(
            title,
            style: const TextStyle(color: Color(0xFF8791A3), fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Color(0xFF20242D),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            color: Color(0xFF8791A3),
            size: 18,
          ),
        ],
      ],
    );

    if (onTap == null) return content;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: content,
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.color = const Color(0xFF20242D),
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 15),
        child: Row(
          children: [
            Icon(
              icon,
              color: color == const Color(0xFF20242D)
                  ? const Color(0xFF8791A3)
                  : color,
              size: 21,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF8791A3),
              size: 19,
            ),
          ],
        ),
      ),
    );
  }
}

// ==================================================
// 이름 변경 바텀시트 (AddTripSheet / EditTripSheet 동일 스타일)
// ==================================================

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initialName});

  final String initialName;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  static const Color primary = Color(0xFF3478EF);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    final nextName = _nameController.text.trim();
    if (nextName == widget.initialName) {
      Navigator.pop(context, false);
      return;
    }

    setState(() => _busy = true);
    try {
      await AuthApi.updateDisplayName(nextName);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthApi.errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        22,
        22,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '이름 변경',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                '새로운 이름을 입력해 주세요.',
                style: TextStyle(color: Color(0xFF8791A3), fontSize: 13),
              ),
              const SizedBox(height: 25),
              const Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: Text(
                  '이름',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              TextFormField(
                controller: _nameController,
                maxLength: 20,
                autofocus: true,
                validator: AuthApi.validateName,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: '이름을 입력해주세요',
                  filled: true,
                  fillColor: const Color(0xFFF7F9FC),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          '변경사항 저장',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================================================
// 비밀번호 변경 바텀시트
// ==================================================

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  static const Color primary = Color(0xFF3478EF);

  final _formKey = GlobalKey<FormState>();
  final _currentPwController = TextEditingController();
  final _newPwController = TextEditingController();
  final _confirmPwController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _busy = false;

  @override
  void dispose() {
    _currentPwController.dispose();
    _newPwController.dispose();
    _confirmPwController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    setState(() => _busy = true);
    try {
      await AuthApi.changePassword(
        _currentPwController.text,
        _newPwController.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(AuthApi.errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _inputDecoration({
    required String hint,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFFF7F9FC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      suffixIcon: IconButton(
        onPressed: onToggle,
        icon: Icon(
          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          color: const Color(0xFF8791A3),
          size: 20,
        ),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        22,
        22,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '비밀번호 변경',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                '영문과 숫자를 포함해 8자 이상으로 설정해 주세요.',
                style: TextStyle(color: Color(0xFF8791A3), fontSize: 13),
              ),
              const SizedBox(height: 25),
              const Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: Text(
                  '현재 비밀번호',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              TextFormField(
                controller: _currentPwController,
                obscureText: _obscureCurrent,
                textInputAction: TextInputAction.next,
                validator: AuthApi.validatePassword,
                decoration: _inputDecoration(
                  hint: '현재 비밀번호 입력',
                  obscure: _obscureCurrent,
                  onToggle: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                ),
              ),
              const SizedBox(height: 16),
              const Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: Text(
                  '새 비밀번호',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              TextFormField(
                controller: _newPwController,
                obscureText: _obscureNew,
                textInputAction: TextInputAction.next,
                validator: AuthApi.validateNewPassword,
                decoration: _inputDecoration(
                  hint: '새 비밀번호 입력 (8자 이상, 영문+숫자)',
                  obscure: _obscureNew,
                  onToggle: () => setState(() => _obscureNew = !_obscureNew),
                ),
              ),
              const SizedBox(height: 16),
              const Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: Text(
                  '새 비밀번호 확인',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              TextFormField(
                controller: _confirmPwController,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                validator: AuthApi.validatePasswordMatch(
                  () => _newPwController.text,
                ),
                onFieldSubmitted: (_) => _submit(),
                decoration: _inputDecoration(
                  hint: '새 비밀번호 다시 입력',
                  obscure: _obscureConfirm,
                  onToggle: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          '비밀번호 변경',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================================================
// 회원 탈퇴 확인 다이얼로그
// ==================================================

class _DeleteConfirmResult {
  const _DeleteConfirmResult({required this.confirmed, this.password});
  final bool confirmed;
  final String? password;
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.requirePassword});

  final bool requirePassword;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _confirm() {
    if (widget.requirePassword && !_formKey.currentState!.validate()) return;

    Navigator.pop(
      context,
      _DeleteConfirmResult(
        confirmed: true,
        password: widget.requirePassword ? _passwordController.text : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        '회원 탈퇴를 진행하겠습니까?',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '탈퇴 시 모든 여행 일정과 지출 기록이 삭제됩니다.\n'
              '삭제한 데이터는 복구할 수 없습니다.',
              style: TextStyle(
                color: Color(0xFF8791A3),
                fontSize: 13,
                height: 1.6,
              ),
            ),
            if (widget.requirePassword) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscure,
                autofocus: true,
                validator: AuthApi.validatePassword,
                onFieldSubmitted: (_) => _confirm(),
                decoration: InputDecoration(
                  hintText: '비밀번호 입력',
                  filled: true,
                  fillColor: const Color(0xFFF7F9FC),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: const Color(0xFF8791A3),
                      size: 20,
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              Text(
                '탈퇴하기를 누르면 ${AuthApi.loginMethodLabel} 본인 확인 창이 열립니다.',
                style: const TextStyle(
                  color: Color(0xFF4268A8),
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            '취소',
            style: TextStyle(
              color: Color(0xFF8791A3),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: _confirm,
          child: const Text(
            '탈퇴하기',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _RegisterCardSheet extends StatefulWidget {
  const _RegisterCardSheet();

  @override
  State<_RegisterCardSheet> createState() => _RegisterCardSheetState();
}

class _RegisterCardSheetState extends State<_RegisterCardSheet> {
  static const Color primary = Color(0xFF3478EF);
  static const Color mutedColor = Color(0xFF8791A3);

  final _formKey = GlobalKey<FormState>();
  final _idController = TextEditingController();
  final _passwordController = TextEditingController();

  String _organization = '0301';
  bool _obscurePassword = true;

  static const Map<String, String> _organizations = {
    '0301': 'KB국민카드',
    '0302': '현대카드',
    '0303': '삼성카드',
    '0304': 'NH농협카드',
    '0305': 'BC카드',
    '0306': '신한카드',
    '0307': '씨티카드',
    '0309': '우리카드',
    '0311': '롯데카드',
    '0313': '하나카드',
    '0315': '전북카드',
    '0316': '광주카드',
    '0320': '수협카드',
    '0321': '제주카드',
  };

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _selectOrganization() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          height: MediaQuery.sizeOf(sheetContext).height * 0.65,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),

              // 상단 핸들
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE1E5EC),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(22, 24, 14, 18),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '카드사 선택',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF20242D),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFF8791A3),
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
                  itemCount: _organizations.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 5),
                  itemBuilder: (context, index) {
                    final entry = _organizations.entries.elementAt(index);
                    final selected = entry.key == _organization;

                    return InkWell(
                      onTap: () {
                        Navigator.pop(sheetContext, entry.key);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFFEEF4FF)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white
                                    : const Color(0xFFF4F6F9),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                Icons.credit_card_rounded,
                                color: selected
                                    ? primary
                                    : const Color(0xFF8791A3),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                entry.value,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: const Color(0xFF20242D),
                                ),
                              ),
                            ),
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              color: selected
                                  ? primary
                                  : const Color(0xFFD5DAE3),
                              size: 23,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() => _organization = selected);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.pop(context, {
      'organization': _organization,
      'id': _idController.text.trim(),
      'password': _passwordController.text,
    });
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFFF7F9FC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE5E9F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: primary, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        24,
        22,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '카드사 등록',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                '카드사 로그인 정보를 입력해 주세요.',
                style: TextStyle(color: mutedColor, fontSize: 13),
              ),
              const SizedBox(height: 25),

              // 카드사 선택
              const Text(
                '카드사',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 9),

              InkWell(
                onTap: _selectOrganization,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F9FC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE5E9F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.credit_card_rounded,
                        color: primary,
                        size: 21,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _organizations[_organization] ?? '카드사 선택',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF20242D),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: mutedColor,
                        size: 24,
                      ),
                    ],
                  ),
                ),
              ),

              // 카드사 아이디
              const Text(
                '아이디',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 9),
              TextFormField(
                controller: _idController,
                textInputAction: TextInputAction.next,
                decoration: _decoration('카드사 로그인 아이디'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return '아이디를 입력해 주세요.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 18),

              // 카드사 비밀번호
              const Text(
                '비밀번호',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 9),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: _decoration('카드사 로그인 비밀번호').copyWith(
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: mutedColor,
                      size: 20,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return '비밀번호를 입력해 주세요.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              // 안내 문구
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: primary, size: 18),
                    SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        '입력한 로그인 정보는 카드사 연동 요청에만 '
                        '사용되며 앱 데이터베이스에 저장하지 않습니다.',
                        style: TextStyle(
                          color: Color(0xFF4268A8),
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 22),

              // 등록 버튼
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: const Text(
                    '카드사 연동하기',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
