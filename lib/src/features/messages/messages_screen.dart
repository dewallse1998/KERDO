import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final SupabaseClient _db = Supabase.instance.client;
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final conversations = await _db
          .from('kerdo_conversations')
          .select('conversation_id,booking_id,updated_at')
          .order('updated_at', ascending: false);
      if (conversations.isEmpty) {
        if (mounted) setState(() => _rows = []);
        return;
      }
      final ids =
          conversations.map((row) => row['booking_id'] as String).toList();
      final bookings = await _db
          .from('kerdo_bookings')
          .select('booking_id,customer_user_id,provider_user_id,status')
          .inFilter('booking_id', ids);
      final bookingById = {
        for (final booking in bookings)
          booking['booking_id'] as String: booking,
      };
      final uid = _db.auth.currentUser!.id;
      if (!mounted) return;
      setState(() {
        _rows = conversations.map((conversation) {
          final booking = bookingById[conversation['booking_id']]!;
          final isProvider = booking['provider_user_id'] == uid;
          return {
            ...Map<String, dynamic>.from(conversation),
            'booking_status': booking['status'],
            'title': isProvider
                ? 'Percakapan dengan pelanggan'
                : 'Percakapan dengan penyedia',
          };
        }).toList();
      });
    } catch (_) {
      if (mounted)
        setState(() => _error =
            'Pesan belum dapat dimuat. Tarik layar untuk mencoba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> row) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _ChatScreen(
        conversationId: row['conversation_id'] as String,
        bookingLabel: (row['booking_id'] as String).substring(0, 8),
      ),
    ));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Pesan'),
          actions: [
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ),
              if (!_loading && _rows.isEmpty && _error == null)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Column(
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded, size: 48),
                      SizedBox(height: 12),
                      Text(
                        'Percakapan tersedia setelah penyedia menerima pesananmu.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              for (final row in _rows)
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                        child: Icon(Icons.chat_bubble_outline)),
                    title: Text(row['title'] as String),
                    subtitle: Text(
                        'Pesanan #${(row['booking_id'] as String).substring(0, 8)} • ${row['booking_status']}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(row),
                  ),
                ),
            ],
          ),
        ),
      );
}

class _ChatScreen extends StatefulWidget {
  const _ChatScreen({
    required this.conversationId,
    required this.bookingLabel,
  });

  final String conversationId;
  final String bookingLabel;

  @override
  State<_ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<_ChatScreen> {
  final SupabaseClient _db = Supabase.instance.client;
  final TextEditingController _composer = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  dynamic _channel;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _channel = _db
        .channel('kerdo-chat-${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'kerdo_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (_) => _loadMessages(),
        )
        .subscribe();
  }

  @override
  void dispose() {
    _composer.dispose();
    if (_channel != null) _db.removeChannel(_channel);
    super.dispose();
  }

  Future<void> _loadMessages() async {
    try {
      final data = await _db
          .from('kerdo_messages')
          .select('message_id,sender_user_id,body,created_at')
          .eq('conversation_id', widget.conversationId)
          .order('created_at');
      if (mounted) {
        setState(() {
          _messages = List<Map<String, dynamic>>.from(data);
          _loading = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Pesan belum dapat dimuat. Periksa koneksi.';
        });
    }
  }

  Future<void> _send() async {
    final body = _composer.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _db.from('kerdo_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_user_id': _db.auth.currentUser!.id,
        'body': body,
      });
      _composer.clear();
      await _loadMessages();
    } catch (_) {
      if (mounted) setState(() => _error = 'Pesan gagal dikirim. Coba lagi.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _db.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: Text('Pesanan #${widget.bookingLabel}')),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadMessages,
                    child: ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final message = _messages[_messages.length - 1 - index];
                        final mine = message['sender_user_id'] == uid;
                        return Align(
                          alignment: mine
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * 0.78),
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: mine
                                  ? Theme.of(context)
                                      .colorScheme
                                      .primaryContainer
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(message['body'] as String),
                          ),
                        );
                      },
                    ),
                  ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _composer,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Tulis pesan...',
                        border: OutlineInputBorder(),
                        counterText: '',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Kirim pesan',
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
