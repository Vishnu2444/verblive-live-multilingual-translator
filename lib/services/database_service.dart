import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../core/constants/app_constants.dart';
import '../models/caption_entry.dart';
import '../models/caption_session.dart';
import '../models/enums.dart';

/// SQLite database service for LiveLingo
class DatabaseService {
  static Database? _database;
  static final DatabaseService _instance = DatabaseService._internal();

  factory DatabaseService() => _instance;
  DatabaseService._internal();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final documentsDir = await getApplicationDocumentsDirectory();
    final path = join(documentsDir.path, AppConstants.dbName);

    return await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onCreate: _createDb,
    );
  }

  Future<void> _createDb(Database db, int version) async {
    await db.execute('''
      CREATE TABLE sessions (
        id TEXT PRIMARY KEY,
        start_time TEXT NOT NULL,
        end_time TEXT,
        source_language TEXT NOT NULL,
        target_language TEXT NOT NULL,
        caption_mode INTEGER NOT NULL,
        audio_source INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE captions (
        id TEXT PRIMARY KEY,
        session_id TEXT NOT NULL,
        original_text TEXT NOT NULL,
        translated_text TEXT,
        source_language TEXT NOT NULL,
        target_language TEXT,
        timestamp TEXT NOT NULL,
        confidence REAL,
        FOREIGN KEY (session_id) REFERENCES sessions(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE preferences (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_captions_session ON captions(session_id)
    ''');
  }

  // Session operations

  Future<void> insertSession(CaptionSession session) async {
    final db = await database;
    await db.insert('sessions', {
      'id': session.id,
      'start_time': session.startTime.toIso8601String(),
      'end_time': session.endTime?.toIso8601String(),
      'source_language': session.sourceLanguageCode,
      'target_language': session.targetLanguageCode,
      'caption_mode': session.captionMode.index,
      'audio_source': session.audioSource.index,
    });
  }

  Future<void> updateSession(CaptionSession session) async {
    final db = await database;
    await db.update(
      'sessions',
      {
        'end_time': session.endTime?.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [session.id],
    );
  }

  Future<List<CaptionSession>> getAllSessions() async {
    final db = await database;
    final sessionRows = await db.query(
      'sessions',
      orderBy: 'start_time DESC',
    );

    List<CaptionSession> sessions = [];
    for (final row in sessionRows) {
      final captionRows = await db.query(
        'captions',
        where: 'session_id = ?',
        whereArgs: [row['id']],
        orderBy: 'timestamp ASC',
      );

      sessions.add(CaptionSession(
        id: row['id'] as String,
        startTime: DateTime.parse(row['start_time'] as String),
        endTime: row['end_time'] != null
            ? DateTime.parse(row['end_time'] as String)
            : null,
        sourceLanguageCode: row['source_language'] as String,
        targetLanguageCode: row['target_language'] as String,
        captionMode: CaptionMode.values[row['caption_mode'] as int],
        audioSource: AudioSource.values[row['audio_source'] as int],
        entries: captionRows
            .map((c) => CaptionEntry(
                  id: c['id'] as String,
                  originalText: c['original_text'] as String,
                  translatedText: c['translated_text'] as String?,
                  sourceLanguage: c['source_language'] as String,
                  targetLanguage: c['target_language'] as String?,
                  timestamp: DateTime.parse(c['timestamp'] as String),
                  confidence: (c['confidence'] as num?)?.toDouble(),
                ))
            .toList(),
      ));
    }

    return sessions;
  }

  Future<void> deleteSession(String sessionId) async {
    final db = await database;
    await db.delete('captions', where: 'session_id = ?', whereArgs: [sessionId]);
    await db.delete('sessions', where: 'id = ?', whereArgs: [sessionId]);
  }

  Future<void> clearAllSessions() async {
    final db = await database;
    await db.delete('captions');
    await db.delete('sessions');
  }

  // Caption operations

  Future<void> insertCaption(String sessionId, CaptionEntry entry) async {
    final db = await database;
    await db.insert('captions', {
      'id': entry.id,
      'session_id': sessionId,
      'original_text': entry.originalText,
      'translated_text': entry.translatedText,
      'source_language': entry.sourceLanguage,
      'target_language': entry.targetLanguage,
      'timestamp': entry.timestamp.toIso8601String(),
      'confidence': entry.confidence,
    });
  }

  // Preferences operations

  Future<void> setPreference(String key, String value) async {
    final db = await database;
    await db.insert(
      'preferences',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> getPreference(String key) async {
    final db = await database;
    final results = await db.query(
      'preferences',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (results.isEmpty) return null;
    return results.first['value'] as String;
  }

  Future<void> close() async {
    final db = await database;
    await db.close();
    _database = null;
  }
}

