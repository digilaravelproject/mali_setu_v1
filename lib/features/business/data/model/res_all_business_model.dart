import 'package:edu_cluezer/core/constent/api_constants.dart';

class BusinessResponse {
  bool? success;
  BusinessData? data;
  String? message;
  Map<String, dynamic>? errors;

  BusinessResponse({this.success, this.data, this.message, this.errors});

  factory BusinessResponse.fromJson(Map<String, dynamic> json) {
    // Check if directly a list response (pagination) or single object
    BusinessData? businessData;
    if (json['data'] != null) {
      if (json['data'] is Map<String, dynamic>) {
        final dataMap = json['data'] as Map<String, dynamic>;
        if (dataMap['business'] != null && dataMap['business'] is Map<String, dynamic>) {
          // Handle single business details response
          businessData = BusinessData(
            data: [Business.fromJson(dataMap['business'])],
          );
        } else if (dataMap['products'] != null && dataMap['products'] is List) {
          // Handle products list response
          businessData = BusinessData(
            data: [],
            products: List<Product>.from(
                (dataMap['products'] as List).whereType<Map<String, dynamic>>().map((x) => Product.fromJson(x))),
          );
        } else if (dataMap['services'] != null && dataMap['services'] is List) {
          // Handle services list response
          businessData = BusinessData(
            data: [],
            services: List<Service>.from(
                (dataMap['services'] as List).whereType<Map<String, dynamic>>().map((x) => Service.fromJson(x))),
          );
        } else if (dataMap['jobs'] != null && dataMap['jobs'] is List) {
          // Handle jobs list response
          businessData = BusinessData(
            data: [],
            jobs: List<Job>.from(
                (dataMap['jobs'] as List).whereType<Map<String, dynamic>>().map((x) => Job.fromJson(x))),
          );
        } else {
          // Standard pagination response
          businessData = BusinessData.fromJson(dataMap);
        }
      } else if (json['data'] is List) {
        // Direct list
        final list = json['data'] as List;
        final maps = list.whereType<Map<String, dynamic>>().toList();
        List<Business> businesses = [];
        List<Job> jobs = [];
        List<Product> products = [];
        List<Service> services = [];
        
        if (maps.isNotEmpty) {
          final first = maps.first;
          if (first.containsKey('title') || first.containsKey('job_type') || first.containsKey('salary_range')) {
            jobs = maps.map((x) => Job.fromJson(x)).toList();
          } else if (first.containsKey('business_name')) {
            businesses = maps.map((x) => Business.fromJson(x)).toList();
          } else {
            products = maps.map((x) => Product.fromJson(x)).toList();
            services = maps.map((x) => Service.fromJson(x)).toList();
            businesses = maps.map((x) => Business.fromJson(x)).toList();
          }
        }
        businessData = BusinessData(
          data: businesses,
          jobs: jobs.isNotEmpty ? jobs : null,
          products: products.isNotEmpty ? products : null,
          services: services.isNotEmpty ? services : null,
        );
      }
    }

    return BusinessResponse(
      success: json['success'] == true || json['success'] == 1,
      message: json['message']?.toString(),
      errors: json['errors'] is Map<String, dynamic> ? json['errors'] : null,
      data: businessData,
    );
  }
}

class BusinessData {
  int? currentPage;
  List<Business>? data;
  int? total;
  String? firstPageUrl;
  String? lastPageUrl;
  String? nextPageUrl;
  String? prevPageUrl;
  int? from;
  int? to;
  int? lastPage;

  List<Product>? products;
  List<Service>? services;
  List<Job>? jobs;

  BusinessData({
    this.currentPage,
    this.data,
    this.total,
    this.firstPageUrl,
    this.lastPageUrl,
    this.nextPageUrl,
    this.prevPageUrl,
    this.from,
    this.to,
    this.lastPage,
    this.products,
    this.services,
    this.jobs,
  });

  factory BusinessData.fromJson(Map<String, dynamic> json) {
    var rawData = json['data'] ?? json['businesses'];
    
    List<Business> businesses = [];
    List<Job> jobsList = [];
    List<Product> productsList = [];
    List<Service> servicesList = [];

    if (rawData != null && rawData is List && rawData.isNotEmpty) {
      final maps = rawData.whereType<Map<String, dynamic>>().toList();
      if (maps.isNotEmpty) {
        final item = maps.first;
        if (item.containsKey('title') || item.containsKey('job_type') || item.containsKey('salary_range')) {
          jobsList = List<Job>.from(maps.map((x) => Job.fromJson(x)));
        } else if (item.containsKey('business_name')) {
          businesses = List<Business>.from(maps.map((x) => Business.fromJson(x)));
        } else if (item.containsKey('cost') || item.containsKey('product_name') || item.containsKey('service_name') || item.containsKey('price')) {
          productsList = List<Product>.from(maps.map((x) => Product.fromJson(x)));
          servicesList = List<Service>.from(maps.map((x) => Service.fromJson(x)));
        }
      }
    }

    return BusinessData(
      currentPage: _asInt(json['current_page']),
      data: businesses.isNotEmpty ? businesses : [],
      total: _asInt(json['total'] ?? json['count']),
      firstPageUrl: json['first_page_url'],
      lastPageUrl: json['last_page_url'],
      nextPageUrl: json['next_page_url'],
      prevPageUrl: json['prev_page_url'],
      from: _asInt(json['from']),
      to: _asInt(json['to']),
      lastPage: _asInt(json['last_page']),
      products: productsList.isNotEmpty
          ? productsList
          : (json['products'] != null
              ? List<Product>.from(json['products'].map((x) => Product.fromJson(x)))
              : null),
      services: servicesList.isNotEmpty
          ? servicesList
          : (json['services'] != null
              ? List<Service>.from(json['services'].map((x) => Service.fromJson(x)))
              : null),
      jobs: jobsList.isNotEmpty 
          ? jobsList 
          : (json['jobs'] != null
              ? List<Job>.from(json['jobs'].map((x) => Job.fromJson(x)))
              : (json['job_postings'] != null
                  ? List<Job>.from(json['job_postings'].map((x) => Job.fromJson(x)))
                  : null)),
    );
  }
}

class Business {
  int? id;
  int? userId;
  String? businessName;
  String? businessType;
  int? categoryId;
  String? description;
  String? contactPhone;
  String? contactEmail;
  String? website;
  String? opening_time;
  String? closing_time;
  bool? is_24_7;
  String? verificationStatus;
  String? verifiedAt;
  String? photo;
  String? subscriptionStatus;
  String? subscriptionExpiresAt;
  int? jobPostingLimit;
  double? KMfromuser;
  String? createdAt;
  String? updatedAt;
  String? status;
  String? state;
  String? district;
  String? taluka;
  String? village;
  String? city;
  String? pincode;
  String? country;
  String? address;
  double? latitude;
  double? longitude;
  User? user;
  Category? category;
  List<Product>? products;
  List<Service>? services;
  List<Job>? jobs;

  Business({
    this.id,
    this.userId,
    this.businessName,
    this.businessType,
    this.categoryId,
    this.description,
    this.contactPhone,
    this.contactEmail,
    this.website,
    this.opening_time,
    this.closing_time,
    this.is_24_7,
    this.verificationStatus,
    this.verifiedAt,
    this.photo,
    this.subscriptionStatus,
    this.subscriptionExpiresAt,
    this.jobPostingLimit,
    this.KMfromuser,
    this.createdAt,
    this.updatedAt,
    this.status,
    this.state,
    this.district,
    this.taluka,
    this.village,
    this.city,
    this.pincode,
    this.country,
    this.address,
    this.latitude,
    this.longitude,
    this.user,
    this.category,
    this.products,
    this.services,
    this.jobs,
  });

  factory Business.fromJson(Map<String, dynamic> json) {
    return Business(
      id: _asInt(json['id']),
      userId: _asInt(json['user_id']),
      businessName: json['business_name'],
      businessType: json['business_type'],
      categoryId: _asInt(json['category_id']),
      description: json['description'],
      contactPhone: json['contact_phone'],
      contactEmail: json['contact_email'],
      website: json['website'],
      opening_time: json['opening_time'],
      closing_time: json['closing_time'],
      is_24_7: json['is_24_7'] == true ||
          json['is_24_7'] == 1 ||
          json['is_24_7'] == 'true' ||
          json['is_24_7'] == '1',
      verificationStatus: json['verification_status'],
      verifiedAt: json['verified_at'],
      photo: json['photo'],
      subscriptionStatus: json['subscription_status'],
      subscriptionExpiresAt: json['subscription_expires_at'],
      jobPostingLimit: _asInt(json['job_posting_limit']),
      KMfromuser: _asDouble(json['KMfromuser']),
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
      status: json['status'],
      state: json['state'],
      district: json['district'],
      address: json['address'],
      taluka: json['taluka'],
      village: json['village'],
      city: json['city'],
      pincode: json['pincode'],
      country: json['country'],
      latitude: _asDouble(json['latitude']),
      longitude: _asDouble(json['longitude']),
      user: json['user'] != null ? User.fromJson(json['user']) : null,
      category: json['category'] != null ? Category.fromJson(json['category']) : null,
      products: json['products'] != null
          ? List<Product>.from(json['products'].map((x) => Product.fromJson(x)))
          : [],
      services: json['services'] != null
          ? List<Service>.from(json['services'].map((x) => Service.fromJson(x)))
          : [],
      jobs: json['jobs'] != null
          ? List<Job>.from(json['jobs'].map((x) => Job.fromJson(x)))
          : (json['job_postings'] != null
              ? List<Job>.from(json['job_postings'].map((x) => Job.fromJson(x)))
              : []),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'business_name': businessName,
      'business_type': businessType,
      'category_id': categoryId,
      'description': description,
      'contact_phone': contactPhone,
      'contact_email': contactEmail,
      'website': website,
      'opening_time': opening_time,
      'closing_time': closing_time,
      'is_24_7': is_24_7,
      'verification_status': verificationStatus,
      'verified_at': verifiedAt,
      'photo': photo,
      'subscription_status': subscriptionStatus,
      'subscription_expires_at': subscriptionExpiresAt,
      'job_posting_limit': jobPostingLimit,
      'KMfromuser': KMfromuser,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'status': status,
      'state': state,
      'district': district,
      'address': address,
      'taluka': taluka,
      'village': village,
      'city': city,
      'pincode': pincode,
      'country': country,
      'latitude': latitude,
      'longitude': longitude,
      'user': user?.toJson(),
      'category': category?.toJson(),
      'products': products?.map((x) => x.toJson()).toList(),
      'services': services?.map((x) => x.toJson()).toList(),
    };
  }
}

class User {
  int? id;
  String? name;
  String? email;
  String? phone;
  int? age;
  String? address;
  String? nearbyLocation;
  String? pincode;
  String? state;
  String? city;
  String? district;
  String? destination;
  String? userType;

  User({
    this.id,
    this.name,
    this.email,
    this.phone,
    this.age,
    this.address,
    this.nearbyLocation,
    this.pincode,
    this.state,
    this.city,
    this.district,
    this.destination,
    this.userType,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: _asInt(json['id']),
      name: json['name'],
      email: json['email'],
      phone: json['phone'],
      age: _asInt(json['age']),
      address: json['address'],
      nearbyLocation: json['nearby_location'],
      pincode: json['pincode'],
      state: json['state'],
      city: json['city'],
      district: json['district'],
      destination: json['destination'],
      userType: json['user_type'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'age': age,
      'address': address,
      'nearby_location': nearbyLocation,
      'pincode': pincode,
      'state': state,
      'city': city,
      'district': district,
      'destination': destination,
      'user_type': userType,
    };
  }
}

class Category {
  int? id;
  String? name;
  String? description;
  String? photo;
  bool? isActive;

  Category({this.id, this.name, this.description, this.photo, this.isActive});

  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: _asInt(json['id']),
      name: json['name'],
      description: json['description'],
      photo: json['photo'],
      isActive: _asBool(json['is_active']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'photo': photo,
      'is_active': isActive,
    };
  }
}

class ProductImage {
  final String? path;
  final String? url;

  ProductImage({this.path, this.url});

  factory ProductImage.fromJson(Map<String, dynamic> json) {
    return ProductImage(
      path: json['path']?.toString(),
      url: json['url']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'path': path,
    'url': url,
  };
}

class Product {
  int? id;
  int? businessId;
  String? name;
  String? description;
  String? cost;
  String? imagePath;
  List<String>? imagePaths;
  List<ProductImage>? images;
  String? status;
  String? createdAt;
  String? updatedAt;
  Business? business;

  Product({
    this.id,
    this.businessId,
    this.name,
    this.description,
    this.cost,
    this.imagePath,
    this.imagePaths,
    this.images,
    this.status,
    this.createdAt,
    this.updatedAt,
    this.business,
  });

  List<String> get allImages {
    final Set<String> set = {};
    if (images != null && images!.isNotEmpty) {
      for (final img in images!) {
        if (img.url != null && img.url!.trim().isNotEmpty) {
          set.add(img.url!.trim());
        } else if (img.path != null && img.path!.trim().isNotEmpty) {
          final p = img.path!.trim().replaceFirst(RegExp(r'^/'), '');
          final base = ApiConstants.imageBaseUrl.replaceFirst(RegExp(r'/$'), '');
          set.add(p.startsWith('http') ? p : '$base/$p');
        }
      }
      if (set.isNotEmpty) return set.toList();
    }
    if (imagePaths != null && imagePaths!.isNotEmpty) {
      for (final p in imagePaths!) {
        if (p.trim().isNotEmpty) {
          final trimmed = p.trim().replaceFirst(RegExp(r'^/'), '');
          final base = ApiConstants.imageBaseUrl.replaceFirst(RegExp(r'/$'), '');
          set.add(trimmed.startsWith('http') ? trimmed : '$base/$trimmed');
        }
      }
      if (set.isNotEmpty) return set.toList();
    }
    if (imagePath != null && imagePath!.trim().isNotEmpty) {
      final p = imagePath!.trim().replaceFirst(RegExp(r'^/'), '');
      final base = ApiConstants.imageBaseUrl.replaceFirst(RegExp(r'/$'), '');
      set.add(p.startsWith('http') ? p : '$base/$p');
    }
    return set.toList();
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    List<String>? paths;
    if (json['image_paths'] is List) {
      paths = (json['image_paths'] as List).map((e) => e.toString()).toList();
    }
    List<ProductImage>? imageList;
    if (json['images'] is List) {
      imageList = (json['images'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => ProductImage.fromJson(e))
          .toList();
    }

    return Product(
      id: _asInt(json['id']),
      businessId: _asInt(json['business_id']),
      name: json['name'],
      description: json['description'],
      cost: json['cost']?.toString(),
      imagePath: json['image_path'],
      imagePaths: paths,
      images: imageList,
      status: json['status'],
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      business: json['business'] != null ? Business.fromJson(json['business']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'name': name,
      'description': description,
      'cost': cost,
      'image_path': imagePath,
      'image_paths': imagePaths,
      'images': images?.map((x) => x.toJson()).toList(),
      'status': status,
      'created_at': createdAt,
      'updated_at': updatedAt,
      if (business != null) 'business': business!.toJson(),
    };
  }
}

class Service {
  int? id;
  int? businessId;
  String? name;
  String? description;
  String? cost;
  String? imagePath;
  List<String>? imagePaths;
  List<ProductImage>? images;
  String? status;
  String? createdAt;
  String? updatedAt;
  Business? business;

  Service({
    this.id,
    this.businessId,
    this.name,
    this.description,
    this.cost,
    this.imagePath,
    this.imagePaths,
    this.images,
    this.status,
    this.createdAt,
    this.updatedAt,
    this.business,
  });

  List<String> get allImages {
    final Set<String> set = {};
    if (images != null && images!.isNotEmpty) {
      for (final img in images!) {
        if (img.url != null && img.url!.trim().isNotEmpty) {
          set.add(img.url!.trim());
        } else if (img.path != null && img.path!.trim().isNotEmpty) {
          final p = img.path!.trim().replaceFirst(RegExp(r'^/'), '');
          final base = ApiConstants.imageBaseUrl.replaceFirst(RegExp(r'/$'), '');
          set.add(p.startsWith('http') ? p : '$base/$p');
        }
      }
      if (set.isNotEmpty) return set.toList();
    }
    if (imagePaths != null && imagePaths!.isNotEmpty) {
      for (final p in imagePaths!) {
        if (p.trim().isNotEmpty) {
          final trimmed = p.trim().replaceFirst(RegExp(r'^/'), '');
          final base = ApiConstants.imageBaseUrl.replaceFirst(RegExp(r'/$'), '');
          set.add(trimmed.startsWith('http') ? trimmed : '$base/$trimmed');
        }
      }
      if (set.isNotEmpty) return set.toList();
    }
    if (imagePath != null && imagePath!.trim().isNotEmpty) {
      final p = imagePath!.trim().replaceFirst(RegExp(r'^/'), '');
      final base = ApiConstants.imageBaseUrl.replaceFirst(RegExp(r'/$'), '');
      set.add(p.startsWith('http') ? p : '$base/$p');
    }
    return set.toList();
  }

  factory Service.fromJson(Map<String, dynamic> json) {
    List<String>? paths;
    if (json['image_paths'] is List) {
      paths = (json['image_paths'] as List).map((e) => e.toString()).toList();
    }
    List<ProductImage>? imageList;
    if (json['images'] is List) {
      imageList = (json['images'] as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => ProductImage.fromJson(e))
          .toList();
    }

    return Service(
      id: _asInt(json['id']),
      businessId: _asInt(json['business_id']),
      name: json['name'],
      description: json['description'],
      cost: json['cost']?.toString(),
      imagePath: json['image_path'],
      imagePaths: paths,
      images: imageList,
      status: json['status'],
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      business: json['business'] != null ? Business.fromJson(json['business']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_id': businessId,
      'name': name,
      'description': description,
      'cost': cost,
      'image_path': imagePath,
      'image_paths': imagePaths,
      'images': images?.map((x) => x.toJson()).toList(),
      'status': status,
      'created_at': createdAt,
      'updated_at': updatedAt,
      if (business != null) 'business': business!.toJson(),
    };
  }
}

class CategoryResponse {
  bool? success;
  CategoryData? data;
  String? message;

  CategoryResponse({this.success, this.data, this.message});

  factory CategoryResponse.fromJson(Map<String, dynamic> json) {
    return CategoryResponse(
      success: json['success'],
      data: json['data'] != null ? CategoryData.fromJson(json['data']) : null,
      message: json['message'],
    );
  }
}

class CategoryData {
  int? currentPage;
  List<Category>? data;
  Category? singleCategory;
  int? total;
  String? firstPageUrl;
  String? lastPageUrl;
  int? lastPage;
  String? nextPageUrl;
  
  CategoryData({
    this.currentPage,
    this.data,
    this.singleCategory,
    this.total,
    this.firstPageUrl,
    this.lastPageUrl,
    this.lastPage,
    this.nextPageUrl,
  });

  factory CategoryData.fromJson(Map<String, dynamic> json) {
    // Check if it's a list response or single object response
    List<Category>? listData;
    Category? singleData;

    if (json['data'] != null && json['data'] is List) {
       listData = List<Category>.from(json['data'].map((x) => Category.fromJson(x)));
    } else if (json['business_category'] != null) {
       singleData = Category.fromJson(json['business_category']);
    }

    return CategoryData(
      currentPage: json['current_page'],
      data: listData ?? [],
      singleCategory: singleData,
      total: json['total'],
      firstPageUrl: json['first_page_url'],
      lastPageUrl: json['last_page_url'],
      lastPage: json['last_page'],
      nextPageUrl: json['next_page_url'],
    );
  }
}

class Job {
  int? id;
  int? businessId;
  String? title;
  String? description;
  String? requirements;
  String? salaryRange;
  String? jobType;
  String? location;
  String? experienceLevel;
  String? employmentType;
  String? category;
  List<String>? skillsRequired;
  List<String>? benefits;
  String? applicationDeadline;
  String? expiresAt;
  bool? isActive;
  String? status;
  String? updatedAt;
  String? createdAt;
  Business? business;
  int? applicationsCount;
  bool? isLiked;

  Job({
    this.id,
    this.businessId,
    this.title,
    this.description,
    this.requirements,
    this.salaryRange,
    this.jobType,
    this.location,
    this.experienceLevel,
    this.employmentType,
    this.category,
    this.skillsRequired,
    this.benefits,
    this.applicationDeadline,
    this.expiresAt,
    this.isActive,
    this.status,
    this.updatedAt,
    this.createdAt,
    this.business,
    this.applicationsCount,
    this.isLiked,
  });

  bool get isExpired {
    if (isActive == false) return true;
    final s = status?.toLowerCase().trim();
    if (s == 'closed' || s == 'expired' || s == 'rejected') return true;

    final now = DateTime.now();

    // Check application deadline ("apply ki date")
    if (applicationDeadline != null && applicationDeadline!.trim().isNotEmpty) {
      try {
        final deadline = DateTime.parse(applicationDeadline!.trim());
        return now.isAfter(deadline);
      } catch (_) {}
    }

    // Fallback only if applicationDeadline is not provided
    if (expiresAt != null && expiresAt!.trim().isNotEmpty) {
      try {
        final expiry = DateTime.parse(expiresAt!.trim());
        return now.isAfter(expiry);
      } catch (_) {}
    }

    return false;
  }

  factory Job.fromJson(Map<String, dynamic> json) {
    return Job(
      id: _asInt(json['id']),
      businessId: _asInt(json['business_id']),
      title: json['title'],
      description: json['description'],
      requirements: json['requirements'],
      salaryRange: json['salary_range'],
      jobType: json['job_type'],
      location: json['location'],
      experienceLevel: json['experience_level'],
      employmentType: json['employment_type'],
      category: json['category'],
      skillsRequired: json['skills_required'] != null
          ? List<String>.from(json['skills_required'])
          : [],
      benefits: json['benefits'] != null
          ? List<String>.from(json['benefits'])
          : [],
      applicationDeadline: json['application_deadline'],
      expiresAt: json['expires_at'],
      isActive: json['is_active'] == 1 || json['is_active'] == true,
      status: json['status'],
      updatedAt: json['updated_at'],
      createdAt: json['created_at'],
      business: json['business'] != null
          ? Business.fromJson(json['business'])
          : null,
      applicationsCount: _asInt(json['applications_count']),
      isLiked: json['is_liked'] == 1 || json['is_liked'] == true,
    );
  }
}

class JobDetailResponse {
  bool? success;
  JobDetailData? data;
  String? message;

  JobDetailResponse({this.success, this.data, this.message});

  factory JobDetailResponse.fromJson(Map<String, dynamic> json) {
    return JobDetailResponse(
      success: json['success'],
      data: json['data'] != null ? JobDetailData.fromJson(json['data']) : null,
      message: json['message'],
    );
  }
}

class JobDetailData {
  Job? job;
  bool? hasApplied;
  List<Job>? similarJobs;

  JobDetailData({this.job, this.hasApplied, this.similarJobs});

  factory JobDetailData.fromJson(Map<String, dynamic> json) {
    return JobDetailData(
      job: json['job'] != null ? Job.fromJson(json['job']) : null,
      hasApplied: _asBool(json['has_applied']),
      similarJobs: json['similar_jobs'] != null
          ? List<Job>.from(json['similar_jobs'].map((x) => Job.fromJson(x)))
          : [],
    );
  }
}

class JobAnalyticsResponse {
  bool? success;
  JobAnalyticsData? data;
  String? message;

  JobAnalyticsResponse({this.success, this.data, this.message});

  factory JobAnalyticsResponse.fromJson(Map<String, dynamic> json) {
    return JobAnalyticsResponse(
      success: json['success'],
      data: json['data'] != null ? JobAnalyticsData.fromJson(json['data']) : null,
      message: json['message'],
    );
  }
}

class JobAnalyticsData {
  int? totalJobs;
  int? activeJobs;
  int? pendingJobs;
  int? totalApplications;
  int? pendingApplications;
  int? acceptedApplications;
  List<dynamic>? recentApplications;

  JobAnalyticsData({
    this.totalJobs,
    this.activeJobs,
    this.pendingJobs,
    this.totalApplications,
    this.pendingApplications,
    this.acceptedApplications,
    this.recentApplications,
  });

  factory JobAnalyticsData.fromJson(Map<String, dynamic> json) {
    return JobAnalyticsData(
      totalJobs: _asInt(json['total_jobs']),
      activeJobs: _asInt(json['active_jobs']),
      pendingJobs: _asInt(json['pending_jobs']),
      totalApplications: _asInt(json['total_applications']),
      pendingApplications: _asInt(json['pending_applications']),
      acceptedApplications: _asInt(json['accepted_applications']),
      recentApplications: json['recent_applications'],
    );
  }
}

class MyApplicationsResponse {
  bool? success;
  MyApplicationsData? data;
  String? message;

  MyApplicationsResponse({this.success, this.data, this.message});

  factory MyApplicationsResponse.fromJson(Map<String, dynamic> json) {
    return MyApplicationsResponse(
      success: json['success'],
      data: json['data'] != null ? MyApplicationsData.fromJson(json['data']) : null,
      message: json['message'],
    );
  }
}

class MyApplicationsData {
  int? currentPage;
  List<JobApplication>? data;
  int? total;
  String? firstPageUrl;
  String? lastPageUrl;
  String? nextPageUrl;
  String? prevPageUrl;
  int? from;
  int? to;
  int? lastPage;

  MyApplicationsData({
    this.currentPage,
    this.data,
    this.total,
    this.firstPageUrl,
    this.lastPageUrl,
    this.nextPageUrl,
    this.prevPageUrl,
    this.from,
    this.to,
    this.lastPage,
  });

  factory MyApplicationsData.fromJson(Map<String, dynamic> json) {
    return MyApplicationsData(
      currentPage: json['current_page'],
      data: json['data'] != null
          ? List<JobApplication>.from(json['data'].map((x) => JobApplication.fromJson(x)))
          : [],
      total: json['total'],
      firstPageUrl: json['first_page_url'],
      lastPageUrl: json['last_page_url'],
      nextPageUrl: json['next_page_url'],
      prevPageUrl: json['prev_page_url'],
      from: json['from'],
      to: json['to'],
      lastPage: json['last_page'],
    );
  }
}

class JobApplication {
  int? id;
  int? userId;
  int? jobPostingId;
  String? coverLetter;
  String? resumeUrl;
  String? additionalInfo;
  String? status;
  String? employerNotes;
  String? appliedAt;
  String? reviewedAt;
  Job? jobPosting;
  User? user;

  JobApplication({
    this.id,
    this.userId,
    this.jobPostingId,
    this.coverLetter,
    this.resumeUrl,
    this.additionalInfo,
    this.status,
    this.employerNotes,
    this.appliedAt,
    this.reviewedAt,
    this.jobPosting,
    this.user,
  });

  factory JobApplication.fromJson(Map<String, dynamic> json) {
    return JobApplication(
      id: _asInt(json['id']),
      userId: _asInt(json['user_id']),
      jobPostingId: _asInt(json['job_posting_id']),
      coverLetter: json['cover_letter'],
      resumeUrl: json['resume_url'],
      additionalInfo: json['additional_info'],
      status: json['status'],
      employerNotes: json['employer_notes'],
      appliedAt: json['applied_at'],
      reviewedAt: json['reviewed_at'],
      jobPosting: json['job_posting'] != null ? Job.fromJson(json['job_posting']) : null,
      user: json['user'] != null ? User.fromJson(json['user']) : null,
    );
  }
}

class JobApplicationsResponse {
  bool? success;
  JobApplicationsData? data;
  String? message;

  JobApplicationsResponse({this.success, this.data, this.message});

  factory JobApplicationsResponse.fromJson(Map<String, dynamic> json) {
    return JobApplicationsResponse(
      success: json['success'],
      data: json['data'] != null ? JobApplicationsData.fromJson(json['data']) : null,
      message: json['message'],
    );
  }
}

class JobApplicationsData {
  Job? job;
  JobApplicationsPagination? applications;

  JobApplicationsData({this.job, this.applications});

  factory JobApplicationsData.fromJson(Map<String, dynamic> json) {
    return JobApplicationsData(
      job: json['job'] != null ? Job.fromJson(json['job']) : null,
      applications: json['applications'] != null ? JobApplicationsPagination.fromJson(json['applications']) : null,
    );
  }
}

class JobApplicationsPagination {
  int? currentPage;
  List<JobApplication>? data;
  int? lastPage;
  int? total;

  JobApplicationsPagination({this.currentPage, this.data, this.lastPage, this.total});

  factory JobApplicationsPagination.fromJson(Map<String, dynamic> json) {
    return JobApplicationsPagination(
      currentPage: _asInt(json['current_page']),
      data: json['data'] != null
          ? List<JobApplication>.from(json['data'].map((x) => JobApplication.fromJson(x)))
          : null,
      lastPage: _asInt(json['last_page']),
      total: _asInt(json['total']),
    );
  }
}

double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value);
  if (value is List && value.isNotEmpty) return _asDouble(value.first);
  return null;
}

int? _asInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value is String) return int.tryParse(value);
  if (value is List && value.isNotEmpty) return _asInt(value.first);
  return null;
}

bool? _asBool(dynamic value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is int) return value == 1;
  if (value is String) {
    String v = value.toLowerCase();
    if (v == 'true' || v == '1') return true;
    if (v == 'false' || v == '0') return false;
  }
  return null;
}
