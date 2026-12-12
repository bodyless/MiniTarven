class UserPersona {
  UserPersona({
    required this.id,
    required this.name,
    this.description = '',
  });

  String id;
  String name;
  String description;

  UserPersona copy() => UserPersona(id: id, name: name, description: description);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
      };

  factory UserPersona.fromJson(Map<String, dynamic> json) {
    return UserPersona(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '你').toString(),
      description: (json['description'] ?? '').toString(),
    );
  }
}
