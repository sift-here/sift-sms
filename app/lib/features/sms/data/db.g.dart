// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'db.dart';

// ignore_for_file: type=lint
class $MessagesTable extends Messages with TableInfo<$MessagesTable, Message> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _threadIdMeta = const VerificationMeta(
    'threadId',
  );
  @override
  late final GeneratedColumn<int> threadId = GeneratedColumn<int>(
    'thread_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _senderKeyMeta = const VerificationMeta(
    'senderKey',
  );
  @override
  late final GeneratedColumn<String> senderKey = GeneratedColumn<String>(
    'sender_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<int> date = GeneratedColumn<int>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateSentMeta = const VerificationMeta(
    'dateSent',
  );
  @override
  late final GeneratedColumn<int> dateSent = GeneratedColumn<int>(
    'date_sent',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<int> type = GeneratedColumn<int>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _readMeta = const VerificationMeta('read');
  @override
  late final GeneratedColumn<bool> read = GeneratedColumn<bool>(
    'read',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("read" IN (0, 1))',
    ),
  );
  static const VerificationMeta _subIdMeta = const VerificationMeta('subId');
  @override
  late final GeneratedColumn<int> subId = GeneratedColumn<int>(
    'sub_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isContactMeta = const VerificationMeta(
    'isContact',
  );
  @override
  late final GeneratedColumn<bool> isContact = GeneratedColumn<bool>(
    'is_contact',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_contact" IN (0, 1))',
    ),
  );
  static const VerificationMeta _contactNameMeta = const VerificationMeta(
    'contactName',
  );
  @override
  late final GeneratedColumn<String> contactName = GeneratedColumn<String>(
    'contact_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<int> category = GeneratedColumn<int>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subMeta = const VerificationMeta('sub');
  @override
  late final GeneratedColumn<int> sub = GeneratedColumn<int>(
    'sub',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ruleMeta = const VerificationMeta('rule');
  @override
  late final GeneratedColumn<String> rule = GeneratedColumn<String>(
    'rule',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _confidenceMeta = const VerificationMeta(
    'confidence',
  );
  @override
  late final GeneratedColumn<double> confidence = GeneratedColumn<double>(
    'confidence',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _otpCodeMeta = const VerificationMeta(
    'otpCode',
  );
  @override
  late final GeneratedColumn<String> otpCode = GeneratedColumn<String>(
    'otp_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _otpValidMsMeta = const VerificationMeta(
    'otpValidMs',
  );
  @override
  late final GeneratedColumn<int> otpValidMs = GeneratedColumn<int>(
    'otp_valid_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _classifierVersionMeta = const VerificationMeta(
    'classifierVersion',
  );
  @override
  late final GeneratedColumn<int> classifierVersion = GeneratedColumn<int>(
    'classifier_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    threadId,
    address,
    senderKey,
    body,
    date,
    dateSent,
    type,
    read,
    subId,
    isContact,
    contactName,
    category,
    sub,
    rule,
    confidence,
    otpCode,
    otpValidMs,
    classifierVersion,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<Message> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('thread_id')) {
      context.handle(
        _threadIdMeta,
        threadId.isAcceptableOrUnknown(data['thread_id']!, _threadIdMeta),
      );
    } else if (isInserting) {
      context.missing(_threadIdMeta);
    }
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    } else if (isInserting) {
      context.missing(_addressMeta);
    }
    if (data.containsKey('sender_key')) {
      context.handle(
        _senderKeyMeta,
        senderKey.isAcceptableOrUnknown(data['sender_key']!, _senderKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_senderKeyMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('date_sent')) {
      context.handle(
        _dateSentMeta,
        dateSent.isAcceptableOrUnknown(data['date_sent']!, _dateSentMeta),
      );
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('read')) {
      context.handle(
        _readMeta,
        read.isAcceptableOrUnknown(data['read']!, _readMeta),
      );
    } else if (isInserting) {
      context.missing(_readMeta);
    }
    if (data.containsKey('sub_id')) {
      context.handle(
        _subIdMeta,
        subId.isAcceptableOrUnknown(data['sub_id']!, _subIdMeta),
      );
    }
    if (data.containsKey('is_contact')) {
      context.handle(
        _isContactMeta,
        isContact.isAcceptableOrUnknown(data['is_contact']!, _isContactMeta),
      );
    } else if (isInserting) {
      context.missing(_isContactMeta);
    }
    if (data.containsKey('contact_name')) {
      context.handle(
        _contactNameMeta,
        contactName.isAcceptableOrUnknown(
          data['contact_name']!,
          _contactNameMeta,
        ),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('sub')) {
      context.handle(
        _subMeta,
        sub.isAcceptableOrUnknown(data['sub']!, _subMeta),
      );
    }
    if (data.containsKey('rule')) {
      context.handle(
        _ruleMeta,
        rule.isAcceptableOrUnknown(data['rule']!, _ruleMeta),
      );
    } else if (isInserting) {
      context.missing(_ruleMeta);
    }
    if (data.containsKey('confidence')) {
      context.handle(
        _confidenceMeta,
        confidence.isAcceptableOrUnknown(data['confidence']!, _confidenceMeta),
      );
    } else if (isInserting) {
      context.missing(_confidenceMeta);
    }
    if (data.containsKey('otp_code')) {
      context.handle(
        _otpCodeMeta,
        otpCode.isAcceptableOrUnknown(data['otp_code']!, _otpCodeMeta),
      );
    }
    if (data.containsKey('otp_valid_ms')) {
      context.handle(
        _otpValidMsMeta,
        otpValidMs.isAcceptableOrUnknown(
          data['otp_valid_ms']!,
          _otpValidMsMeta,
        ),
      );
    }
    if (data.containsKey('classifier_version')) {
      context.handle(
        _classifierVersionMeta,
        classifierVersion.isAcceptableOrUnknown(
          data['classifier_version']!,
          _classifierVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_classifierVersionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Message map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Message(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      threadId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}thread_id'],
      )!,
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      )!,
      senderKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sender_key'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}date'],
      )!,
      dateSent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}date_sent'],
      ),
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}type'],
      )!,
      read: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}read'],
      )!,
      subId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sub_id'],
      ),
      isContact: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_contact'],
      )!,
      contactName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}contact_name'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}category'],
      )!,
      sub: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sub'],
      ),
      rule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rule'],
      )!,
      confidence: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}confidence'],
      )!,
      otpCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}otp_code'],
      ),
      otpValidMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}otp_valid_ms'],
      ),
      classifierVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}classifier_version'],
      )!,
    );
  }

  @override
  $MessagesTable createAlias(String alias) {
    return $MessagesTable(attachedDatabase, alias);
  }
}

class Message extends DataClass implements Insertable<Message> {
  /// Provider `_id`. A key, not a high-water mark — see SmsRepository.
  final int id;
  final int threadId;
  final String address;

  /// `SenderInfo.key` — the same sender across routes (`AX-HDFCBK-T` → `HDFCBK`).
  final String senderKey;
  final String body;

  /// Milliseconds since epoch.
  final int date;
  final int? dateSent;

  /// 1 inbox, 2 sent, 3 draft, 4 outbox, 5 failed, 6 queued. The list shows 1 and 2.
  final int type;
  final bool read;

  /// SIM subscription (dual SIM), when the phone reports it.
  final int? subId;
  final bool isContact;
  final String? contactName;

  /// `SmsCategory.index`: 0 personal, 1 transactions, 2 promotions.
  final int category;

  /// `SmsSub.index` or null: 0 otp, 1 service, 2 government.
  final int? sub;
  final String rule;
  final double confidence;
  final String? otpCode;
  final int? otpValidMs;

  /// `classifierVersion` that produced category/sub/otp; older rows are re-sorted.
  final int classifierVersion;
  const Message({
    required this.id,
    required this.threadId,
    required this.address,
    required this.senderKey,
    required this.body,
    required this.date,
    this.dateSent,
    required this.type,
    required this.read,
    this.subId,
    required this.isContact,
    this.contactName,
    required this.category,
    this.sub,
    required this.rule,
    required this.confidence,
    this.otpCode,
    this.otpValidMs,
    required this.classifierVersion,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['thread_id'] = Variable<int>(threadId);
    map['address'] = Variable<String>(address);
    map['sender_key'] = Variable<String>(senderKey);
    map['body'] = Variable<String>(body);
    map['date'] = Variable<int>(date);
    if (!nullToAbsent || dateSent != null) {
      map['date_sent'] = Variable<int>(dateSent);
    }
    map['type'] = Variable<int>(type);
    map['read'] = Variable<bool>(read);
    if (!nullToAbsent || subId != null) {
      map['sub_id'] = Variable<int>(subId);
    }
    map['is_contact'] = Variable<bool>(isContact);
    if (!nullToAbsent || contactName != null) {
      map['contact_name'] = Variable<String>(contactName);
    }
    map['category'] = Variable<int>(category);
    if (!nullToAbsent || sub != null) {
      map['sub'] = Variable<int>(sub);
    }
    map['rule'] = Variable<String>(rule);
    map['confidence'] = Variable<double>(confidence);
    if (!nullToAbsent || otpCode != null) {
      map['otp_code'] = Variable<String>(otpCode);
    }
    if (!nullToAbsent || otpValidMs != null) {
      map['otp_valid_ms'] = Variable<int>(otpValidMs);
    }
    map['classifier_version'] = Variable<int>(classifierVersion);
    return map;
  }

  MessagesCompanion toCompanion(bool nullToAbsent) {
    return MessagesCompanion(
      id: Value(id),
      threadId: Value(threadId),
      address: Value(address),
      senderKey: Value(senderKey),
      body: Value(body),
      date: Value(date),
      dateSent: dateSent == null && nullToAbsent
          ? const Value.absent()
          : Value(dateSent),
      type: Value(type),
      read: Value(read),
      subId: subId == null && nullToAbsent
          ? const Value.absent()
          : Value(subId),
      isContact: Value(isContact),
      contactName: contactName == null && nullToAbsent
          ? const Value.absent()
          : Value(contactName),
      category: Value(category),
      sub: sub == null && nullToAbsent ? const Value.absent() : Value(sub),
      rule: Value(rule),
      confidence: Value(confidence),
      otpCode: otpCode == null && nullToAbsent
          ? const Value.absent()
          : Value(otpCode),
      otpValidMs: otpValidMs == null && nullToAbsent
          ? const Value.absent()
          : Value(otpValidMs),
      classifierVersion: Value(classifierVersion),
    );
  }

  factory Message.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Message(
      id: serializer.fromJson<int>(json['id']),
      threadId: serializer.fromJson<int>(json['threadId']),
      address: serializer.fromJson<String>(json['address']),
      senderKey: serializer.fromJson<String>(json['senderKey']),
      body: serializer.fromJson<String>(json['body']),
      date: serializer.fromJson<int>(json['date']),
      dateSent: serializer.fromJson<int?>(json['dateSent']),
      type: serializer.fromJson<int>(json['type']),
      read: serializer.fromJson<bool>(json['read']),
      subId: serializer.fromJson<int?>(json['subId']),
      isContact: serializer.fromJson<bool>(json['isContact']),
      contactName: serializer.fromJson<String?>(json['contactName']),
      category: serializer.fromJson<int>(json['category']),
      sub: serializer.fromJson<int?>(json['sub']),
      rule: serializer.fromJson<String>(json['rule']),
      confidence: serializer.fromJson<double>(json['confidence']),
      otpCode: serializer.fromJson<String?>(json['otpCode']),
      otpValidMs: serializer.fromJson<int?>(json['otpValidMs']),
      classifierVersion: serializer.fromJson<int>(json['classifierVersion']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'threadId': serializer.toJson<int>(threadId),
      'address': serializer.toJson<String>(address),
      'senderKey': serializer.toJson<String>(senderKey),
      'body': serializer.toJson<String>(body),
      'date': serializer.toJson<int>(date),
      'dateSent': serializer.toJson<int?>(dateSent),
      'type': serializer.toJson<int>(type),
      'read': serializer.toJson<bool>(read),
      'subId': serializer.toJson<int?>(subId),
      'isContact': serializer.toJson<bool>(isContact),
      'contactName': serializer.toJson<String?>(contactName),
      'category': serializer.toJson<int>(category),
      'sub': serializer.toJson<int?>(sub),
      'rule': serializer.toJson<String>(rule),
      'confidence': serializer.toJson<double>(confidence),
      'otpCode': serializer.toJson<String?>(otpCode),
      'otpValidMs': serializer.toJson<int?>(otpValidMs),
      'classifierVersion': serializer.toJson<int>(classifierVersion),
    };
  }

  Message copyWith({
    int? id,
    int? threadId,
    String? address,
    String? senderKey,
    String? body,
    int? date,
    Value<int?> dateSent = const Value.absent(),
    int? type,
    bool? read,
    Value<int?> subId = const Value.absent(),
    bool? isContact,
    Value<String?> contactName = const Value.absent(),
    int? category,
    Value<int?> sub = const Value.absent(),
    String? rule,
    double? confidence,
    Value<String?> otpCode = const Value.absent(),
    Value<int?> otpValidMs = const Value.absent(),
    int? classifierVersion,
  }) => Message(
    id: id ?? this.id,
    threadId: threadId ?? this.threadId,
    address: address ?? this.address,
    senderKey: senderKey ?? this.senderKey,
    body: body ?? this.body,
    date: date ?? this.date,
    dateSent: dateSent.present ? dateSent.value : this.dateSent,
    type: type ?? this.type,
    read: read ?? this.read,
    subId: subId.present ? subId.value : this.subId,
    isContact: isContact ?? this.isContact,
    contactName: contactName.present ? contactName.value : this.contactName,
    category: category ?? this.category,
    sub: sub.present ? sub.value : this.sub,
    rule: rule ?? this.rule,
    confidence: confidence ?? this.confidence,
    otpCode: otpCode.present ? otpCode.value : this.otpCode,
    otpValidMs: otpValidMs.present ? otpValidMs.value : this.otpValidMs,
    classifierVersion: classifierVersion ?? this.classifierVersion,
  );
  Message copyWithCompanion(MessagesCompanion data) {
    return Message(
      id: data.id.present ? data.id.value : this.id,
      threadId: data.threadId.present ? data.threadId.value : this.threadId,
      address: data.address.present ? data.address.value : this.address,
      senderKey: data.senderKey.present ? data.senderKey.value : this.senderKey,
      body: data.body.present ? data.body.value : this.body,
      date: data.date.present ? data.date.value : this.date,
      dateSent: data.dateSent.present ? data.dateSent.value : this.dateSent,
      type: data.type.present ? data.type.value : this.type,
      read: data.read.present ? data.read.value : this.read,
      subId: data.subId.present ? data.subId.value : this.subId,
      isContact: data.isContact.present ? data.isContact.value : this.isContact,
      contactName: data.contactName.present
          ? data.contactName.value
          : this.contactName,
      category: data.category.present ? data.category.value : this.category,
      sub: data.sub.present ? data.sub.value : this.sub,
      rule: data.rule.present ? data.rule.value : this.rule,
      confidence: data.confidence.present
          ? data.confidence.value
          : this.confidence,
      otpCode: data.otpCode.present ? data.otpCode.value : this.otpCode,
      otpValidMs: data.otpValidMs.present
          ? data.otpValidMs.value
          : this.otpValidMs,
      classifierVersion: data.classifierVersion.present
          ? data.classifierVersion.value
          : this.classifierVersion,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Message(')
          ..write('id: $id, ')
          ..write('threadId: $threadId, ')
          ..write('address: $address, ')
          ..write('senderKey: $senderKey, ')
          ..write('body: $body, ')
          ..write('date: $date, ')
          ..write('dateSent: $dateSent, ')
          ..write('type: $type, ')
          ..write('read: $read, ')
          ..write('subId: $subId, ')
          ..write('isContact: $isContact, ')
          ..write('contactName: $contactName, ')
          ..write('category: $category, ')
          ..write('sub: $sub, ')
          ..write('rule: $rule, ')
          ..write('confidence: $confidence, ')
          ..write('otpCode: $otpCode, ')
          ..write('otpValidMs: $otpValidMs, ')
          ..write('classifierVersion: $classifierVersion')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    threadId,
    address,
    senderKey,
    body,
    date,
    dateSent,
    type,
    read,
    subId,
    isContact,
    contactName,
    category,
    sub,
    rule,
    confidence,
    otpCode,
    otpValidMs,
    classifierVersion,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Message &&
          other.id == this.id &&
          other.threadId == this.threadId &&
          other.address == this.address &&
          other.senderKey == this.senderKey &&
          other.body == this.body &&
          other.date == this.date &&
          other.dateSent == this.dateSent &&
          other.type == this.type &&
          other.read == this.read &&
          other.subId == this.subId &&
          other.isContact == this.isContact &&
          other.contactName == this.contactName &&
          other.category == this.category &&
          other.sub == this.sub &&
          other.rule == this.rule &&
          other.confidence == this.confidence &&
          other.otpCode == this.otpCode &&
          other.otpValidMs == this.otpValidMs &&
          other.classifierVersion == this.classifierVersion);
}

class MessagesCompanion extends UpdateCompanion<Message> {
  final Value<int> id;
  final Value<int> threadId;
  final Value<String> address;
  final Value<String> senderKey;
  final Value<String> body;
  final Value<int> date;
  final Value<int?> dateSent;
  final Value<int> type;
  final Value<bool> read;
  final Value<int?> subId;
  final Value<bool> isContact;
  final Value<String?> contactName;
  final Value<int> category;
  final Value<int?> sub;
  final Value<String> rule;
  final Value<double> confidence;
  final Value<String?> otpCode;
  final Value<int?> otpValidMs;
  final Value<int> classifierVersion;
  const MessagesCompanion({
    this.id = const Value.absent(),
    this.threadId = const Value.absent(),
    this.address = const Value.absent(),
    this.senderKey = const Value.absent(),
    this.body = const Value.absent(),
    this.date = const Value.absent(),
    this.dateSent = const Value.absent(),
    this.type = const Value.absent(),
    this.read = const Value.absent(),
    this.subId = const Value.absent(),
    this.isContact = const Value.absent(),
    this.contactName = const Value.absent(),
    this.category = const Value.absent(),
    this.sub = const Value.absent(),
    this.rule = const Value.absent(),
    this.confidence = const Value.absent(),
    this.otpCode = const Value.absent(),
    this.otpValidMs = const Value.absent(),
    this.classifierVersion = const Value.absent(),
  });
  MessagesCompanion.insert({
    this.id = const Value.absent(),
    required int threadId,
    required String address,
    required String senderKey,
    required String body,
    required int date,
    this.dateSent = const Value.absent(),
    required int type,
    required bool read,
    this.subId = const Value.absent(),
    required bool isContact,
    this.contactName = const Value.absent(),
    required int category,
    this.sub = const Value.absent(),
    required String rule,
    required double confidence,
    this.otpCode = const Value.absent(),
    this.otpValidMs = const Value.absent(),
    required int classifierVersion,
  }) : threadId = Value(threadId),
       address = Value(address),
       senderKey = Value(senderKey),
       body = Value(body),
       date = Value(date),
       type = Value(type),
       read = Value(read),
       isContact = Value(isContact),
       category = Value(category),
       rule = Value(rule),
       confidence = Value(confidence),
       classifierVersion = Value(classifierVersion);
  static Insertable<Message> custom({
    Expression<int>? id,
    Expression<int>? threadId,
    Expression<String>? address,
    Expression<String>? senderKey,
    Expression<String>? body,
    Expression<int>? date,
    Expression<int>? dateSent,
    Expression<int>? type,
    Expression<bool>? read,
    Expression<int>? subId,
    Expression<bool>? isContact,
    Expression<String>? contactName,
    Expression<int>? category,
    Expression<int>? sub,
    Expression<String>? rule,
    Expression<double>? confidence,
    Expression<String>? otpCode,
    Expression<int>? otpValidMs,
    Expression<int>? classifierVersion,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (threadId != null) 'thread_id': threadId,
      if (address != null) 'address': address,
      if (senderKey != null) 'sender_key': senderKey,
      if (body != null) 'body': body,
      if (date != null) 'date': date,
      if (dateSent != null) 'date_sent': dateSent,
      if (type != null) 'type': type,
      if (read != null) 'read': read,
      if (subId != null) 'sub_id': subId,
      if (isContact != null) 'is_contact': isContact,
      if (contactName != null) 'contact_name': contactName,
      if (category != null) 'category': category,
      if (sub != null) 'sub': sub,
      if (rule != null) 'rule': rule,
      if (confidence != null) 'confidence': confidence,
      if (otpCode != null) 'otp_code': otpCode,
      if (otpValidMs != null) 'otp_valid_ms': otpValidMs,
      if (classifierVersion != null) 'classifier_version': classifierVersion,
    });
  }

  MessagesCompanion copyWith({
    Value<int>? id,
    Value<int>? threadId,
    Value<String>? address,
    Value<String>? senderKey,
    Value<String>? body,
    Value<int>? date,
    Value<int?>? dateSent,
    Value<int>? type,
    Value<bool>? read,
    Value<int?>? subId,
    Value<bool>? isContact,
    Value<String?>? contactName,
    Value<int>? category,
    Value<int?>? sub,
    Value<String>? rule,
    Value<double>? confidence,
    Value<String?>? otpCode,
    Value<int?>? otpValidMs,
    Value<int>? classifierVersion,
  }) {
    return MessagesCompanion(
      id: id ?? this.id,
      threadId: threadId ?? this.threadId,
      address: address ?? this.address,
      senderKey: senderKey ?? this.senderKey,
      body: body ?? this.body,
      date: date ?? this.date,
      dateSent: dateSent ?? this.dateSent,
      type: type ?? this.type,
      read: read ?? this.read,
      subId: subId ?? this.subId,
      isContact: isContact ?? this.isContact,
      contactName: contactName ?? this.contactName,
      category: category ?? this.category,
      sub: sub ?? this.sub,
      rule: rule ?? this.rule,
      confidence: confidence ?? this.confidence,
      otpCode: otpCode ?? this.otpCode,
      otpValidMs: otpValidMs ?? this.otpValidMs,
      classifierVersion: classifierVersion ?? this.classifierVersion,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (threadId.present) {
      map['thread_id'] = Variable<int>(threadId.value);
    }
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (senderKey.present) {
      map['sender_key'] = Variable<String>(senderKey.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (date.present) {
      map['date'] = Variable<int>(date.value);
    }
    if (dateSent.present) {
      map['date_sent'] = Variable<int>(dateSent.value);
    }
    if (type.present) {
      map['type'] = Variable<int>(type.value);
    }
    if (read.present) {
      map['read'] = Variable<bool>(read.value);
    }
    if (subId.present) {
      map['sub_id'] = Variable<int>(subId.value);
    }
    if (isContact.present) {
      map['is_contact'] = Variable<bool>(isContact.value);
    }
    if (contactName.present) {
      map['contact_name'] = Variable<String>(contactName.value);
    }
    if (category.present) {
      map['category'] = Variable<int>(category.value);
    }
    if (sub.present) {
      map['sub'] = Variable<int>(sub.value);
    }
    if (rule.present) {
      map['rule'] = Variable<String>(rule.value);
    }
    if (confidence.present) {
      map['confidence'] = Variable<double>(confidence.value);
    }
    if (otpCode.present) {
      map['otp_code'] = Variable<String>(otpCode.value);
    }
    if (otpValidMs.present) {
      map['otp_valid_ms'] = Variable<int>(otpValidMs.value);
    }
    if (classifierVersion.present) {
      map['classifier_version'] = Variable<int>(classifierVersion.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagesCompanion(')
          ..write('id: $id, ')
          ..write('threadId: $threadId, ')
          ..write('address: $address, ')
          ..write('senderKey: $senderKey, ')
          ..write('body: $body, ')
          ..write('date: $date, ')
          ..write('dateSent: $dateSent, ')
          ..write('type: $type, ')
          ..write('read: $read, ')
          ..write('subId: $subId, ')
          ..write('isContact: $isContact, ')
          ..write('contactName: $contactName, ')
          ..write('category: $category, ')
          ..write('sub: $sub, ')
          ..write('rule: $rule, ')
          ..write('confidence: $confidence, ')
          ..write('otpCode: $otpCode, ')
          ..write('otpValidMs: $otpValidMs, ')
          ..write('classifierVersion: $classifierVersion')
          ..write(')'))
        .toString();
  }
}

class $MetaTable extends Meta with TableInfo<$MetaTable, MetaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<MetaData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  MetaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetaData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $MetaTable createAlias(String alias) {
    return $MetaTable(attachedDatabase, alias);
  }
}

class MetaData extends DataClass implements Insertable<MetaData> {
  final String key;
  final String value;
  const MetaData({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  MetaCompanion toCompanion(bool nullToAbsent) {
    return MetaCompanion(key: Value(key), value: Value(value));
  }

  factory MetaData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetaData(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  MetaData copyWith({String? key, String? value}) =>
      MetaData(key: key ?? this.key, value: value ?? this.value);
  MetaData copyWithCompanion(MetaCompanion data) {
    return MetaData(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetaData(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetaData && other.key == this.key && other.value == this.value);
}

class MetaCompanion extends UpdateCompanion<MetaData> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const MetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<MetaData> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return MetaCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SeenTable extends Seen with TableInfo<$SeenTable, SeenMark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SeenTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _convKeyMeta = const VerificationMeta(
    'convKey',
  );
  @override
  late final GeneratedColumn<String> convKey = GeneratedColumn<String>(
    'conv_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _untilMsMeta = const VerificationMeta(
    'untilMs',
  );
  @override
  late final GeneratedColumn<int> untilMs = GeneratedColumn<int>(
    'until_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [convKey, untilMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'seen';
  @override
  VerificationContext validateIntegrity(
    Insertable<SeenMark> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('conv_key')) {
      context.handle(
        _convKeyMeta,
        convKey.isAcceptableOrUnknown(data['conv_key']!, _convKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_convKeyMeta);
    }
    if (data.containsKey('until_ms')) {
      context.handle(
        _untilMsMeta,
        untilMs.isAcceptableOrUnknown(data['until_ms']!, _untilMsMeta),
      );
    } else if (isInserting) {
      context.missing(_untilMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {convKey};
  @override
  SeenMark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SeenMark(
      convKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conv_key'],
      )!,
      untilMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}until_ms'],
      )!,
    );
  }

  @override
  $SeenTable createAlias(String alias) {
    return $SeenTable(attachedDatabase, alias);
  }
}

class SeenMark extends DataClass implements Insertable<SeenMark> {
  /// [conversationKey] of the conversation.
  final String convKey;
  final int untilMs;
  const SeenMark({required this.convKey, required this.untilMs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['conv_key'] = Variable<String>(convKey);
    map['until_ms'] = Variable<int>(untilMs);
    return map;
  }

  SeenCompanion toCompanion(bool nullToAbsent) {
    return SeenCompanion(convKey: Value(convKey), untilMs: Value(untilMs));
  }

  factory SeenMark.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SeenMark(
      convKey: serializer.fromJson<String>(json['convKey']),
      untilMs: serializer.fromJson<int>(json['untilMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'convKey': serializer.toJson<String>(convKey),
      'untilMs': serializer.toJson<int>(untilMs),
    };
  }

  SeenMark copyWith({String? convKey, int? untilMs}) => SeenMark(
    convKey: convKey ?? this.convKey,
    untilMs: untilMs ?? this.untilMs,
  );
  SeenMark copyWithCompanion(SeenCompanion data) {
    return SeenMark(
      convKey: data.convKey.present ? data.convKey.value : this.convKey,
      untilMs: data.untilMs.present ? data.untilMs.value : this.untilMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SeenMark(')
          ..write('convKey: $convKey, ')
          ..write('untilMs: $untilMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(convKey, untilMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SeenMark &&
          other.convKey == this.convKey &&
          other.untilMs == this.untilMs);
}

class SeenCompanion extends UpdateCompanion<SeenMark> {
  final Value<String> convKey;
  final Value<int> untilMs;
  final Value<int> rowid;
  const SeenCompanion({
    this.convKey = const Value.absent(),
    this.untilMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SeenCompanion.insert({
    required String convKey,
    required int untilMs,
    this.rowid = const Value.absent(),
  }) : convKey = Value(convKey),
       untilMs = Value(untilMs);
  static Insertable<SeenMark> custom({
    Expression<String>? convKey,
    Expression<int>? untilMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (convKey != null) 'conv_key': convKey,
      if (untilMs != null) 'until_ms': untilMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SeenCompanion copyWith({
    Value<String>? convKey,
    Value<int>? untilMs,
    Value<int>? rowid,
  }) {
    return SeenCompanion(
      convKey: convKey ?? this.convKey,
      untilMs: untilMs ?? this.untilMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (convKey.present) {
      map['conv_key'] = Variable<String>(convKey.value);
    }
    if (untilMs.present) {
      map['until_ms'] = Variable<int>(untilMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SeenCompanion(')
          ..write('convKey: $convKey, ')
          ..write('untilMs: $untilMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StarsTable extends Stars with TableInfo<$StarsTable, Star> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StarsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<int> messageId = GeneratedColumn<int>(
    'message_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<int> date = GeneratedColumn<int>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _starredAtMeta = const VerificationMeta(
    'starredAt',
  );
  @override
  late final GeneratedColumn<int> starredAt = GeneratedColumn<int>(
    'starred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [messageId, date, starredAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stars';
  @override
  VerificationContext validateIntegrity(
    Insertable<Star> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    } else if (isInserting) {
      context.missing(_messageIdMeta);
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('starred_at')) {
      context.handle(
        _starredAtMeta,
        starredAt.isAcceptableOrUnknown(data['starred_at']!, _starredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_starredAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {messageId, date};
  @override
  Star map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Star(
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}message_id'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}date'],
      )!,
      starredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}starred_at'],
      )!,
    );
  }

  @override
  $StarsTable createAlias(String alias) {
    return $StarsTable(attachedDatabase, alias);
  }
}

class Star extends DataClass implements Insertable<Star> {
  final int messageId;
  final int date;
  final int starredAt;
  const Star({
    required this.messageId,
    required this.date,
    required this.starredAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['message_id'] = Variable<int>(messageId);
    map['date'] = Variable<int>(date);
    map['starred_at'] = Variable<int>(starredAt);
    return map;
  }

  StarsCompanion toCompanion(bool nullToAbsent) {
    return StarsCompanion(
      messageId: Value(messageId),
      date: Value(date),
      starredAt: Value(starredAt),
    );
  }

  factory Star.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Star(
      messageId: serializer.fromJson<int>(json['messageId']),
      date: serializer.fromJson<int>(json['date']),
      starredAt: serializer.fromJson<int>(json['starredAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'messageId': serializer.toJson<int>(messageId),
      'date': serializer.toJson<int>(date),
      'starredAt': serializer.toJson<int>(starredAt),
    };
  }

  Star copyWith({int? messageId, int? date, int? starredAt}) => Star(
    messageId: messageId ?? this.messageId,
    date: date ?? this.date,
    starredAt: starredAt ?? this.starredAt,
  );
  Star copyWithCompanion(StarsCompanion data) {
    return Star(
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      date: data.date.present ? data.date.value : this.date,
      starredAt: data.starredAt.present ? data.starredAt.value : this.starredAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Star(')
          ..write('messageId: $messageId, ')
          ..write('date: $date, ')
          ..write('starredAt: $starredAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(messageId, date, starredAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Star &&
          other.messageId == this.messageId &&
          other.date == this.date &&
          other.starredAt == this.starredAt);
}

class StarsCompanion extends UpdateCompanion<Star> {
  final Value<int> messageId;
  final Value<int> date;
  final Value<int> starredAt;
  final Value<int> rowid;
  const StarsCompanion({
    this.messageId = const Value.absent(),
    this.date = const Value.absent(),
    this.starredAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StarsCompanion.insert({
    required int messageId,
    required int date,
    required int starredAt,
    this.rowid = const Value.absent(),
  }) : messageId = Value(messageId),
       date = Value(date),
       starredAt = Value(starredAt);
  static Insertable<Star> custom({
    Expression<int>? messageId,
    Expression<int>? date,
    Expression<int>? starredAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (messageId != null) 'message_id': messageId,
      if (date != null) 'date': date,
      if (starredAt != null) 'starred_at': starredAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StarsCompanion copyWith({
    Value<int>? messageId,
    Value<int>? date,
    Value<int>? starredAt,
    Value<int>? rowid,
  }) {
    return StarsCompanion(
      messageId: messageId ?? this.messageId,
      date: date ?? this.date,
      starredAt: starredAt ?? this.starredAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (messageId.present) {
      map['message_id'] = Variable<int>(messageId.value);
    }
    if (date.present) {
      map['date'] = Variable<int>(date.value);
    }
    if (starredAt.present) {
      map['starred_at'] = Variable<int>(starredAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StarsCompanion(')
          ..write('messageId: $messageId, ')
          ..write('date: $date, ')
          ..write('starredAt: $starredAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$SiftDb extends GeneratedDatabase {
  _$SiftDb(QueryExecutor e) : super(e);
  $SiftDbManager get managers => $SiftDbManager(this);
  late final $MessagesTable messages = $MessagesTable(this);
  late final $MetaTable meta = $MetaTable(this);
  late final $SeenTable seen = $SeenTable(this);
  late final $StarsTable stars = $StarsTable(this);
  late final Index messagesDate = Index(
    'messages_date',
    'CREATE INDEX messages_date ON messages (date)',
  );
  late final Index messagesCategoryDate = Index(
    'messages_category_date',
    'CREATE INDEX messages_category_date ON messages (category, date)',
  );
  late final Index messagesCategoryRead = Index(
    'messages_category_read',
    'CREATE INDEX messages_category_read ON messages (category, read)',
  );
  late final Index messagesThread = Index(
    'messages_thread',
    'CREATE INDEX messages_thread ON messages (thread_id)',
  );
  late final Index messagesSenderDate = Index(
    'messages_sender_date',
    'CREATE INDEX messages_sender_date ON messages (sender_key, date)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    messages,
    meta,
    seen,
    stars,
    messagesDate,
    messagesCategoryDate,
    messagesCategoryRead,
    messagesThread,
    messagesSenderDate,
  ];
}

typedef $$MessagesTableCreateCompanionBuilder =
    MessagesCompanion Function({
      Value<int> id,
      required int threadId,
      required String address,
      required String senderKey,
      required String body,
      required int date,
      Value<int?> dateSent,
      required int type,
      required bool read,
      Value<int?> subId,
      required bool isContact,
      Value<String?> contactName,
      required int category,
      Value<int?> sub,
      required String rule,
      required double confidence,
      Value<String?> otpCode,
      Value<int?> otpValidMs,
      required int classifierVersion,
    });
typedef $$MessagesTableUpdateCompanionBuilder =
    MessagesCompanion Function({
      Value<int> id,
      Value<int> threadId,
      Value<String> address,
      Value<String> senderKey,
      Value<String> body,
      Value<int> date,
      Value<int?> dateSent,
      Value<int> type,
      Value<bool> read,
      Value<int?> subId,
      Value<bool> isContact,
      Value<String?> contactName,
      Value<int> category,
      Value<int?> sub,
      Value<String> rule,
      Value<double> confidence,
      Value<String?> otpCode,
      Value<int?> otpValidMs,
      Value<int> classifierVersion,
    });

class $$MessagesTableFilterComposer extends Composer<_$SiftDb, $MessagesTable> {
  $$MessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get threadId => $composableBuilder(
    column: $table.threadId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get senderKey => $composableBuilder(
    column: $table.senderKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dateSent => $composableBuilder(
    column: $table.dateSent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get read => $composableBuilder(
    column: $table.read,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get subId => $composableBuilder(
    column: $table.subId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isContact => $composableBuilder(
    column: $table.isContact,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contactName => $composableBuilder(
    column: $table.contactName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sub => $composableBuilder(
    column: $table.sub,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rule => $composableBuilder(
    column: $table.rule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get otpCode => $composableBuilder(
    column: $table.otpCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get otpValidMs => $composableBuilder(
    column: $table.otpValidMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get classifierVersion => $composableBuilder(
    column: $table.classifierVersion,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MessagesTableOrderingComposer
    extends Composer<_$SiftDb, $MessagesTable> {
  $$MessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get threadId => $composableBuilder(
    column: $table.threadId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get senderKey => $composableBuilder(
    column: $table.senderKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dateSent => $composableBuilder(
    column: $table.dateSent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get read => $composableBuilder(
    column: $table.read,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get subId => $composableBuilder(
    column: $table.subId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isContact => $composableBuilder(
    column: $table.isContact,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contactName => $composableBuilder(
    column: $table.contactName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sub => $composableBuilder(
    column: $table.sub,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rule => $composableBuilder(
    column: $table.rule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get otpCode => $composableBuilder(
    column: $table.otpCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get otpValidMs => $composableBuilder(
    column: $table.otpValidMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get classifierVersion => $composableBuilder(
    column: $table.classifierVersion,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MessagesTableAnnotationComposer
    extends Composer<_$SiftDb, $MessagesTable> {
  $$MessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get threadId =>
      $composableBuilder(column: $table.threadId, builder: (column) => column);

  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<String> get senderKey =>
      $composableBuilder(column: $table.senderKey, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<int> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<int> get dateSent =>
      $composableBuilder(column: $table.dateSent, builder: (column) => column);

  GeneratedColumn<int> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<bool> get read =>
      $composableBuilder(column: $table.read, builder: (column) => column);

  GeneratedColumn<int> get subId =>
      $composableBuilder(column: $table.subId, builder: (column) => column);

  GeneratedColumn<bool> get isContact =>
      $composableBuilder(column: $table.isContact, builder: (column) => column);

  GeneratedColumn<String> get contactName => $composableBuilder(
    column: $table.contactName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<int> get sub =>
      $composableBuilder(column: $table.sub, builder: (column) => column);

  GeneratedColumn<String> get rule =>
      $composableBuilder(column: $table.rule, builder: (column) => column);

  GeneratedColumn<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => column,
  );

  GeneratedColumn<String> get otpCode =>
      $composableBuilder(column: $table.otpCode, builder: (column) => column);

  GeneratedColumn<int> get otpValidMs => $composableBuilder(
    column: $table.otpValidMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get classifierVersion => $composableBuilder(
    column: $table.classifierVersion,
    builder: (column) => column,
  );
}

class $$MessagesTableTableManager
    extends
        RootTableManager<
          _$SiftDb,
          $MessagesTable,
          Message,
          $$MessagesTableFilterComposer,
          $$MessagesTableOrderingComposer,
          $$MessagesTableAnnotationComposer,
          $$MessagesTableCreateCompanionBuilder,
          $$MessagesTableUpdateCompanionBuilder,
          (Message, BaseReferences<_$SiftDb, $MessagesTable, Message>),
          Message,
          PrefetchHooks Function()
        > {
  $$MessagesTableTableManager(_$SiftDb db, $MessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> threadId = const Value.absent(),
                Value<String> address = const Value.absent(),
                Value<String> senderKey = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int> date = const Value.absent(),
                Value<int?> dateSent = const Value.absent(),
                Value<int> type = const Value.absent(),
                Value<bool> read = const Value.absent(),
                Value<int?> subId = const Value.absent(),
                Value<bool> isContact = const Value.absent(),
                Value<String?> contactName = const Value.absent(),
                Value<int> category = const Value.absent(),
                Value<int?> sub = const Value.absent(),
                Value<String> rule = const Value.absent(),
                Value<double> confidence = const Value.absent(),
                Value<String?> otpCode = const Value.absent(),
                Value<int?> otpValidMs = const Value.absent(),
                Value<int> classifierVersion = const Value.absent(),
              }) => MessagesCompanion(
                id: id,
                threadId: threadId,
                address: address,
                senderKey: senderKey,
                body: body,
                date: date,
                dateSent: dateSent,
                type: type,
                read: read,
                subId: subId,
                isContact: isContact,
                contactName: contactName,
                category: category,
                sub: sub,
                rule: rule,
                confidence: confidence,
                otpCode: otpCode,
                otpValidMs: otpValidMs,
                classifierVersion: classifierVersion,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int threadId,
                required String address,
                required String senderKey,
                required String body,
                required int date,
                Value<int?> dateSent = const Value.absent(),
                required int type,
                required bool read,
                Value<int?> subId = const Value.absent(),
                required bool isContact,
                Value<String?> contactName = const Value.absent(),
                required int category,
                Value<int?> sub = const Value.absent(),
                required String rule,
                required double confidence,
                Value<String?> otpCode = const Value.absent(),
                Value<int?> otpValidMs = const Value.absent(),
                required int classifierVersion,
              }) => MessagesCompanion.insert(
                id: id,
                threadId: threadId,
                address: address,
                senderKey: senderKey,
                body: body,
                date: date,
                dateSent: dateSent,
                type: type,
                read: read,
                subId: subId,
                isContact: isContact,
                contactName: contactName,
                category: category,
                sub: sub,
                rule: rule,
                confidence: confidence,
                otpCode: otpCode,
                otpValidMs: otpValidMs,
                classifierVersion: classifierVersion,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$SiftDb,
      $MessagesTable,
      Message,
      $$MessagesTableFilterComposer,
      $$MessagesTableOrderingComposer,
      $$MessagesTableAnnotationComposer,
      $$MessagesTableCreateCompanionBuilder,
      $$MessagesTableUpdateCompanionBuilder,
      (Message, BaseReferences<_$SiftDb, $MessagesTable, Message>),
      Message,
      PrefetchHooks Function()
    >;
typedef $$MetaTableCreateCompanionBuilder =
    MetaCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$MetaTableUpdateCompanionBuilder =
    MetaCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$MetaTableFilterComposer extends Composer<_$SiftDb, $MetaTable> {
  $$MetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MetaTableOrderingComposer extends Composer<_$SiftDb, $MetaTable> {
  $$MetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MetaTableAnnotationComposer extends Composer<_$SiftDb, $MetaTable> {
  $$MetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$MetaTableTableManager
    extends
        RootTableManager<
          _$SiftDb,
          $MetaTable,
          MetaData,
          $$MetaTableFilterComposer,
          $$MetaTableOrderingComposer,
          $$MetaTableAnnotationComposer,
          $$MetaTableCreateCompanionBuilder,
          $$MetaTableUpdateCompanionBuilder,
          (MetaData, BaseReferences<_$SiftDb, $MetaTable, MetaData>),
          MetaData,
          PrefetchHooks Function()
        > {
  $$MetaTableTableManager(_$SiftDb db, $MetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => MetaCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MetaTableProcessedTableManager =
    ProcessedTableManager<
      _$SiftDb,
      $MetaTable,
      MetaData,
      $$MetaTableFilterComposer,
      $$MetaTableOrderingComposer,
      $$MetaTableAnnotationComposer,
      $$MetaTableCreateCompanionBuilder,
      $$MetaTableUpdateCompanionBuilder,
      (MetaData, BaseReferences<_$SiftDb, $MetaTable, MetaData>),
      MetaData,
      PrefetchHooks Function()
    >;
typedef $$SeenTableCreateCompanionBuilder =
    SeenCompanion Function({
      required String convKey,
      required int untilMs,
      Value<int> rowid,
    });
typedef $$SeenTableUpdateCompanionBuilder =
    SeenCompanion Function({
      Value<String> convKey,
      Value<int> untilMs,
      Value<int> rowid,
    });

class $$SeenTableFilterComposer extends Composer<_$SiftDb, $SeenTable> {
  $$SeenTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get convKey => $composableBuilder(
    column: $table.convKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get untilMs => $composableBuilder(
    column: $table.untilMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SeenTableOrderingComposer extends Composer<_$SiftDb, $SeenTable> {
  $$SeenTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get convKey => $composableBuilder(
    column: $table.convKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get untilMs => $composableBuilder(
    column: $table.untilMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SeenTableAnnotationComposer extends Composer<_$SiftDb, $SeenTable> {
  $$SeenTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get convKey =>
      $composableBuilder(column: $table.convKey, builder: (column) => column);

  GeneratedColumn<int> get untilMs =>
      $composableBuilder(column: $table.untilMs, builder: (column) => column);
}

class $$SeenTableTableManager
    extends
        RootTableManager<
          _$SiftDb,
          $SeenTable,
          SeenMark,
          $$SeenTableFilterComposer,
          $$SeenTableOrderingComposer,
          $$SeenTableAnnotationComposer,
          $$SeenTableCreateCompanionBuilder,
          $$SeenTableUpdateCompanionBuilder,
          (SeenMark, BaseReferences<_$SiftDb, $SeenTable, SeenMark>),
          SeenMark,
          PrefetchHooks Function()
        > {
  $$SeenTableTableManager(_$SiftDb db, $SeenTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SeenTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SeenTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SeenTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> convKey = const Value.absent(),
                Value<int> untilMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SeenCompanion(
                convKey: convKey,
                untilMs: untilMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String convKey,
                required int untilMs,
                Value<int> rowid = const Value.absent(),
              }) => SeenCompanion.insert(
                convKey: convKey,
                untilMs: untilMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SeenTableProcessedTableManager =
    ProcessedTableManager<
      _$SiftDb,
      $SeenTable,
      SeenMark,
      $$SeenTableFilterComposer,
      $$SeenTableOrderingComposer,
      $$SeenTableAnnotationComposer,
      $$SeenTableCreateCompanionBuilder,
      $$SeenTableUpdateCompanionBuilder,
      (SeenMark, BaseReferences<_$SiftDb, $SeenTable, SeenMark>),
      SeenMark,
      PrefetchHooks Function()
    >;
typedef $$StarsTableCreateCompanionBuilder =
    StarsCompanion Function({
      required int messageId,
      required int date,
      required int starredAt,
      Value<int> rowid,
    });
typedef $$StarsTableUpdateCompanionBuilder =
    StarsCompanion Function({
      Value<int> messageId,
      Value<int> date,
      Value<int> starredAt,
      Value<int> rowid,
    });

class $$StarsTableFilterComposer extends Composer<_$SiftDb, $StarsTable> {
  $$StarsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get starredAt => $composableBuilder(
    column: $table.starredAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StarsTableOrderingComposer extends Composer<_$SiftDb, $StarsTable> {
  $$StarsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get starredAt => $composableBuilder(
    column: $table.starredAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StarsTableAnnotationComposer extends Composer<_$SiftDb, $StarsTable> {
  $$StarsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<int> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<int> get starredAt =>
      $composableBuilder(column: $table.starredAt, builder: (column) => column);
}

class $$StarsTableTableManager
    extends
        RootTableManager<
          _$SiftDb,
          $StarsTable,
          Star,
          $$StarsTableFilterComposer,
          $$StarsTableOrderingComposer,
          $$StarsTableAnnotationComposer,
          $$StarsTableCreateCompanionBuilder,
          $$StarsTableUpdateCompanionBuilder,
          (Star, BaseReferences<_$SiftDb, $StarsTable, Star>),
          Star,
          PrefetchHooks Function()
        > {
  $$StarsTableTableManager(_$SiftDb db, $StarsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StarsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StarsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StarsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> messageId = const Value.absent(),
                Value<int> date = const Value.absent(),
                Value<int> starredAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StarsCompanion(
                messageId: messageId,
                date: date,
                starredAt: starredAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int messageId,
                required int date,
                required int starredAt,
                Value<int> rowid = const Value.absent(),
              }) => StarsCompanion.insert(
                messageId: messageId,
                date: date,
                starredAt: starredAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StarsTableProcessedTableManager =
    ProcessedTableManager<
      _$SiftDb,
      $StarsTable,
      Star,
      $$StarsTableFilterComposer,
      $$StarsTableOrderingComposer,
      $$StarsTableAnnotationComposer,
      $$StarsTableCreateCompanionBuilder,
      $$StarsTableUpdateCompanionBuilder,
      (Star, BaseReferences<_$SiftDb, $StarsTable, Star>),
      Star,
      PrefetchHooks Function()
    >;

class $SiftDbManager {
  final _$SiftDb _db;
  $SiftDbManager(this._db);
  $$MessagesTableTableManager get messages =>
      $$MessagesTableTableManager(_db, _db.messages);
  $$MetaTableTableManager get meta => $$MetaTableTableManager(_db, _db.meta);
  $$SeenTableTableManager get seen => $$SeenTableTableManager(_db, _db.seen);
  $$StarsTableTableManager get stars =>
      $$StarsTableTableManager(_db, _db.stars);
}
