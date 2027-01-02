import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../../../core/services/google_places_service.dart';
import 'package:edu_cluezer/widgets/custom_snack_bar.dart';
import 'package:edu_cluezer/widgets/name_field_component.dart';
import 'package:edu_cluezer/widgets/phone_field_component.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:file_picker/file_picker.dart';

import '../../../../../core/routes/app_routes.dart';
import '../../../service/auth_service.dart';
import '../../../../../core/services/deep_link_service.dart';
import '../../../../../core/helper/form_validator.dart';
import '../../../../../core/helper/pincode_helper.dart';
import '../../../../../core/helper/location_helper.dart';
import '../../../../../core/constent/api_constants.dart';
import '../../../../../core/network/api_client.dart';
import '../../../../../core/constent/app_constants.dart';
import '../../../../../core/storage/shared_prefs.dart';
import '../../../../../core/storage/token_manger.dart';
import '../../../../referral/data/models/referral_model.dart';
import '../../data/model/req_register_model.dart';
import '../../domain/usecase/register_usecase.dart';

class RegisterController extends GetxController {
  /// For Double Back Exit
  DateTime? lastPressedTime;
  final canExit = false.obs;

  void handleBack() {
    final now = DateTime.now();
    if (lastPressedTime == null ||
        now.difference(lastPressedTime!) > const Duration(seconds: 2)) {
      lastPressedTime = now;
      canExit.value = true;
      CustomSnackBar.showInfo(
        message: "back_message".tr,
      );
      // Reset canExit after 2 seconds
      Future.delayed(const Duration(seconds: 2), () {
        canExit.value = false;
      });
      return;
    }
    if (Get.key.currentState?.canPop() == true) {
      Get.back();
    } else {
      Get.offAllNamed(AppRoutes.login);
    }
  }

  /// FORM KEY
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  
  /// NAME FIELD COMPONENT KEY
  final GlobalKey<NameFieldComponentState> nameFieldKey = GlobalKey<NameFieldComponentState>();
  
  /// PHONE FIELD COMPONENT KEY
  final GlobalKey<PhoneFieldComponentState> phoneFieldKey = GlobalKey<PhoneFieldComponentState>();
  final RxBool isPhoneVerified = false.obs;

  /// FIELD KEYS FOR AUTO-SCROLL ON VALIDATION ERROR
  final GlobalKey casteCertificateKey = GlobalKey();
  final GlobalKey emailKey = GlobalKey();
  final GlobalKey dobKey = GlobalKey();
  final GlobalKey addressKey = GlobalKey();
  final GlobalKey pinCodeKey = GlobalKey();
  final GlobalKey stateKey = GlobalKey();
  final GlobalKey districtKey = GlobalKey();
  final GlobalKey cityKey = GlobalKey();
  final GlobalKey villageKey = GlobalKey();
  final GlobalKey userTypeKey = GlobalKey();
  final GlobalKey respectedPersonNameKey = GlobalKey();
  final GlobalKey respectedPersonMobileKey = GlobalKey();
  final GlobalKey passwordKey = GlobalKey();
  final GlobalKey confirmPasswordKey = GlobalKey();
  final GlobalKey termsKey = GlobalKey();

  /// TERMS & CONDITIONS & COMMUNITY ACCEPTANCE
  final isAcceptedTerms = false.obs;
  final termsError = false.obs;

  /// Smoothly scroll to the field with error
  void scrollToKey(GlobalKey key) {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (key.currentContext != null) {
        Scrollable.ensureVisible(
          key.currentContext!,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
          alignment: 0.15,
        );
      }
    });
  }

  /// BASIC DETAILS
  var selectedBirthDate = Rxn<DateTime>();
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController emailCtrl = TextEditingController();
  final TextEditingController ageCtrl = TextEditingController();
  final TextEditingController mobileCtrl = TextEditingController();
  final TextEditingController userTypeCtrl = TextEditingController();
  final TextEditingController respectedPersonNameCtrl = TextEditingController();
  final TextEditingController respectedPersonMobileCtrl = TextEditingController();

  /// ADDRESS DETAILS
  final TextEditingController addressCtrl = TextEditingController();
  final TextEditingController nearbyLocationCtrl = TextEditingController();
  final TextEditingController roadNumberCtrl = TextEditingController();
  final TextEditingController cityCtrl = TextEditingController();
  final TextEditingController stateCtrl = TextEditingController();
  final TextEditingController pinCodeCtrl = TextEditingController();
  final TextEditingController districtCtrl = TextEditingController();
  final TextEditingController sectorCtrl = TextEditingController();
  final TextEditingController destinationCtrl = TextEditingController();
  final TextEditingController villageCtrl = TextEditingController();

  /// Google Places Location Coordinates
  final RxnDouble selectedLatitude = RxnDouble();
  final RxnDouble selectedLongitude = RxnDouble();
  final RxString selectedLocationName = "".obs;

  void onGooglePlaceSelected(PlaceDetails details) {
    pinCodeCtrl.removeListener(_onPincodeChanged);
    selectedLatitude.value = details.latitude;
    selectedLongitude.value = details.longitude;
    selectedLocationName.value = details.displayName.isNotEmpty ? details.displayName : details.city;

    if (details.formattedAddress.isNotEmpty) {
      addressCtrl.text = details.formattedAddress;
    }
    if (details.postalCode.isNotEmpty) {
      pinCodeCtrl.text = details.postalCode;
    }
    if (details.state.isNotEmpty) {
      stateCtrl.text = details.state;
    }
    if (details.district.isNotEmpty) {
      districtCtrl.text = details.district;
    }
    if (details.city.isNotEmpty) {
      cityCtrl.text = details.city;
    }
    if (details.taluka.isNotEmpty) {
      destinationCtrl.text = details.taluka;
      sectorCtrl.text = details.taluka;
    }
    if (details.village.isNotEmpty) {
      villageCtrl.text = details.village;
    }
    pinCodeCtrl.addListener(_onPincodeChanged);
    CustomSnackBar.showSuccess(message: "location_autofill_success".tr);
  }

  /// PROFESSIONAL DETAILS
  final TextEditingController occupationCtrl = TextEditingController();
  final TextEditingController referralCtrl = TextEditingController();
  final TextEditingController companynameCtrl = TextEditingController();
  final TextEditingController deptCtrl = TextEditingController();
  final TextEditingController designationCtrl = TextEditingController();

  /// SECURITY
  final TextEditingController passwordCtrl = TextEditingController();
  final TextEditingController confirmPasswordCtrl = TextEditingController();

  /// CASTE CERTIFICATE
  final casteCertificatePath = ''.obs;
  final casteCertificateFileName = ''.obs;
  final casteCertificateError = ''.obs;
  File? casteCertificateFile;
  final isLoading = false.obs;
  String? casteCertificateBase64;

  /// PINCODE AUTO-FILL
  final isFetchingPincode = false.obs;

  /// REFERRAL VERIFICATION
  final isFetchingReferral = false.obs;
  final referralUserData = Rxn<VolunteerInfo>();
  final referralError = ''.obs;
  Timer? _referralDebounce;
  String _lastCheckedCode = '';
  final ApiClient _apiClient = Get.isRegistered<ApiClient>() ? Get.find<ApiClient>() : ApiClient();

  final usertypeList = [
    'General(Member Mali Setu)',
    'Business',
    'Matrimony',
    'Volunteer'
  ];

  final occupationList = [
    'Service',
    'Business',
    'Student',
    'Not Working'
  ];

  String _getApiUserType(String displayType) {
    switch (displayType) {
      case 'General(Member Mali Setu)':
        return 'general';
      case 'Business':
        return 'business';
      case 'Matrimony':
        return 'matrimony';
      case 'Volunteer':
        return 'volunteer';
      default:
        return displayType.toLowerCase();
    }
  }

  /// PASSWORD VISIBILITY
  final isCnfPasswordValue = false.obs;
  final isPasswordValue = false.obs;

  @override
  void onInit() {
    super.onInit();

    // If user is already logged in, they should never land on Register screen
    if (DeepLinkService.isUserLoggedIn) {
      debugPrint("DEBUG_REGISTER: User already logged in, redirecting to Splash");
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Get.offAllNamed(AppRoutes.splash);
      });
      return;
    }
    
    // Check for arguments (email from Social Login, user_type from Volunteer prompt)
    if (Get.arguments != null && Get.arguments is Map) {
      if (Get.arguments['email'] != null) {
        emailCtrl.text = Get.arguments['email'].toString();
      }
      if (Get.arguments['user_type'] != null) {
        final argType = Get.arguments['user_type'].toString().toLowerCase().trim();
        if (argType == 'volunteer') {
          userTypeCtrl.text = 'Volunteer';
        } else if (argType == 'business') {
          userTypeCtrl.text = 'Business';
        } else if (argType == 'matrimony') {
          userTypeCtrl.text = 'Matrimony';
        } else if (argType == 'general') {
          userTypeCtrl.text = 'General(Member Mali Setu)';
        }
      }
      if (Get.arguments['referral_code'] != null) {
        referralCtrl.text = Get.arguments['referral_code'].toString();
      }
    }

    // Check for referral code from arguments, query parameters, or pending storage
    if (referralCtrl.text.trim().isEmpty) {
      String? incomingRefCode;
      if (Get.arguments is Map && Get.arguments['referral_code'] != null) {
        incomingRefCode = Get.arguments['referral_code']?.toString();
      }
      incomingRefCode ??= Get.parameters['referral_code'];
      incomingRefCode ??= SharedPrefs.getString(AppConstants.pendingReferralCodePref);

      if (incomingRefCode != null && incomingRefCode.trim().isNotEmpty) {
        referralCtrl.text = incomingRefCode.trim();
      }
    }

    // Listen to pincode changes for auto-fill
    pinCodeCtrl.addListener(_onPincodeChanged);

    // Listen to referral code changes
    referralCtrl.addListener(_onReferralCodeChanged);
    if (referralCtrl.text.trim().isNotEmpty) {
      fetchReferralUser(referralCtrl.text.trim());
    }
  }

  /// Handle referral code typing with debounce
  void _onReferralCodeChanged() {
    final code = referralCtrl.text.trim();
    _referralDebounce?.cancel();

    if (code.isEmpty) {
      _lastCheckedCode = '';
      referralUserData.value = null;
      referralError.value = '';
      isFetchingReferral.value = false;
      return;
    }

    if (code == _lastCheckedCode && referralUserData.value != null) return;

    if (code.length < 3) {
      referralUserData.value = null;
      referralError.value = '';
      isFetchingReferral.value = false;
      return;
    }

    _referralDebounce = Timer(const Duration(milliseconds: 450), () {
      fetchReferralUser(code);
    });
  }

  /// Fetch user details of the given referral code
  Future<void> fetchReferralUser(String code) async {
    final cleanCode = code.trim();
    if (cleanCode.isEmpty) return;

    _lastCheckedCode = cleanCode;
    isFetchingReferral.value = true;
    referralError.value = '';

    try {
      final response = await _apiClient.get(
        ApiConstants.referralVolunteer(cleanCode),
      );

      if (response.statusCode == 200 && response.data != null) {
        final resData = response.data;
        if (resData is Map && (resData['success'] == true || resData['data'] != null)) {
          final data = resData['data'] is Map ? resData['data'] : resData;
          final volunteer = VolunteerInfo.fromJson(data);
          referralUserData.value = volunteer;
          referralError.value = '';
        } else {
          referralUserData.value = null;
          referralError.value = resData['message']?.toString() ?? "Invalid referral code";
        }
      } else {
        referralUserData.value = null;
        referralError.value = response.data?['message']?.toString() ?? "Invalid referral code";
      }
    } catch (e) {
      debugPrint("Error fetching referral user: $e");
      referralUserData.value = null;
      referralError.value = "Referral code not found";
    } finally {
      isFetchingReferral.value = false;
    }
  }

  /// Clear referral code field and state
  void clearReferralCode() {
    referralCtrl.clear();
    _lastCheckedCode = '';
    referralUserData.value = null;
    referralError.value = '';
    isFetchingReferral.value = false;
    _referralDebounce?.cancel();
  }

  /// Handle pincode changes for auto-fill
  void _onPincodeChanged() {
    final pincode = pinCodeCtrl.text.trim();

    // Only fetch if pincode is exactly 6 digits
    if (pincode.length == 6 && int.tryParse(pincode) != null) {
      _fetchAddressFromPincode(pincode);
    }
  }

  /// Fetch address details from pincode API
  Future<void> _fetchAddressFromPincode(String pincode) async {
    try {
      isFetchingPincode.value = true;

      // Show loading message
      Get.showSnackbar(
        const GetSnackBar(
          message: "Fetching address details...",
          duration: Duration(seconds: 2),
          backgroundColor: Colors.blue,
          icon: Icon(Icons.location_searching, color: Colors.white),
        ),
      );

      final response = await PincodeHelper.fetchAddressFromPincode(pincode);

      if (response != null) {
        print("DEBUG_PINCODE: ========================================");
        print("DEBUG_PINCODE: Pincode API Response: $response");
        print("DEBUG_PINCODE: State: ${response.state}");
        print("DEBUG_PINCODE: District: ${response.district}");
        print("DEBUG_PINCODE: City: ${response.country}");
        print("DEBUG_PINCODE: Country: ${response.division}");
        print("DEBUG_PINCODE: ========================================");

        // Auto-fill state, district, and city from first PostOffice object
        stateCtrl.text = response.state;
        districtCtrl.text = response.district;
        destinationCtrl.text = response.block;
        villageCtrl.text = response.name;
        cityCtrl.text = response.country; // Post office name as city

        CustomSnackBar.showSuccess(
          message: "Address details fetched successfully!",
        );
      } else {
        CustomSnackBar.showError(
          message: "Invalid pincode or no data found",
        );
        // Clear fields on error
        stateCtrl.clear();
        districtCtrl.clear();
        cityCtrl.clear();
      }
    } catch (e) {
      print("DEBUG_PINCODE: ❌ Error fetching pincode: $e");
      CustomSnackBar.showError(
        message: "Failed to fetch address details",
      );
      // Clear fields on error
      stateCtrl.clear();
      districtCtrl.clear();
      cityCtrl.clear();
    } finally {
      isFetchingPincode.value = false;
    }
  }

  /// VALIDATE STATE
  String? validateState(String? value) {
    if (value == null || value.isEmpty) {
      return "Please enter pincode to auto-fill state";
    }
    return null;
  }

  /// VALIDATE DISTRICT
  String? validateDistrict(String? value) {
    if (value == null || value.isEmpty) {
      return "Please enter pincode to auto-fill district";
    }
    return null;
  }

  /// VALIDATE CITY
  String? validateCity(String? value) {
    if (value == null || value.isEmpty) {
      return "Please enter pincode to auto-fill city";
    }
    return null;
  }

  Future<void> pickCasteCertificate() async {
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      );

      if (result != null && result.files.single.path != null) {
        final filePath = result.files.single.path!;
        final file = File(filePath);

        final fileSize = await file.length();
        const maxSize = 5 * 1024 * 1024; // 5MB

        if (fileSize > maxSize) {
          casteCertificateError.value = "File size must be less than 5MB";
          return;
        }

        // Check file type
        final extension = result.files.single.extension?.toLowerCase() ?? '';
        if (!['jpg', 'jpeg', 'png', 'pdf'].contains(extension)) {
          casteCertificateError.value =
              "Only JPG, PNG, and PDF files are allowed";
          return;
        }

        casteCertificateFile = file;
        casteCertificatePath.value = filePath;
        casteCertificateFileName.value = result.files.single.name;
        casteCertificateError.value = ''; // Clear any previous error

        CustomSnackBar.showSuccess(
          message: "Caste certificate uploaded successfully",
        );
      }
    } catch (e) {
      casteCertificateError.value = "Failed to upload file: ${e.toString()}";
      debugPrint("Error picking caste certificate: $e");
    }
  }

  /// REMOVE CASTE CERTIFICATE
  void removeCasteCertificate() {
    casteCertificatePath.value = '';
    casteCertificateFileName.value = '';
    casteCertificateError.value = '';
    casteCertificateFile = null;
    casteCertificateBase64 = null;
  }

  final RegisterUseCase registerUseCase;

  RegisterController({required this.registerUseCase});

  /// Register Action
  Future<void> onRegister() async {
    // Clear all validation errors first
    casteCertificateError.value = '';
    termsError.value = false;

    print("call registration function ");

    // Validate name fields (inner Form - triggers visual error display)
    final nameValidationError = nameFieldKey.currentState?.validate();
    final isNameValid = nameValidationError == null;

    // Validate phone field (triggers visual error display)
    final phoneValidationError = phoneFieldKey.currentState?.validate();
    final isPhoneValid = phoneValidationError == null;

    // Validate form (triggers all inline validators for other fields)
    bool isFormValid = formKey.currentState?.validate() ?? false;

    // Check errors in top-to-bottom visual order:

    // 1. Name fields (Title, First Name, Last Name)
    if (!isNameValid) {
      scrollToKey(nameFieldKey);
      CustomSnackBar.showError(
        message: nameValidationError,
      );
      return;
    }

    // 2. Email
    final emailError = FormValidator.email(emailCtrl.text);
    if (emailError != null) {
      scrollToKey(emailKey);
      CustomSnackBar.showError(message: emailError);
      return;
    }

    // 3. Date of Birth
    final dobError = FormValidator.dob(ageCtrl.text);
    if (dobError != null) {
      scrollToKey(dobKey);
      CustomSnackBar.showError(message: dobError);
      return;
    }

    // 4. Phone
    if (!isPhoneValid) {
      scrollToKey(phoneFieldKey);
      CustomSnackBar.showError(
        message: phoneValidationError,
      );
      return;
    }

    // 4.1 Mobile OTP Verification Check
    final bool isVerified = phoneFieldKey.currentState?.isVerified == true || isPhoneVerified.value;
    if (!isVerified) {
      scrollToKey(phoneFieldKey);
      if (Get.context != null) {
        PhoneFieldComponent.showNotVerifiedDialog(
          context: Get.context!,
          onVerifyTap: () {
            scrollToKey(phoneFieldKey);
            if (phoneFieldKey.currentState?.isOtpSentState == true) {
              phoneFieldKey.currentState?.focusFirstOtpBox();
            } else {
              phoneFieldKey.currentState?.sendOtp();
            }
          },
        );
      } else {
        CustomSnackBar.showError(message: "Please verify your mobile number with OTP");
      }
      return;
    }

    // 5. Address
    final addressError = FormValidator.emptycheck(addressCtrl.text, "address".tr);
    if (addressError != null) {
      scrollToKey(addressKey);
      CustomSnackBar.showError(message: addressError);
      return;
    }

    // 6. Pincode
    final pincodeError = FormValidator.pincode(pinCodeCtrl.text);
    if (pincodeError != null) {
      scrollToKey(pinCodeKey);
      CustomSnackBar.showError(
        message: pincodeError == "No Match" ? "Please enter valid 6-digit pincode" : pincodeError,
      );
      return;
    }

    // 7. State
    if (stateCtrl.text.trim().isEmpty) {
      scrollToKey(stateKey);
      CustomSnackBar.showError(message: "Please enter state");
      return;
    }

    // 8. District / City
    if (districtCtrl.text.trim().isEmpty) {
      scrollToKey(districtKey);
      CustomSnackBar.showError(message: "Please enter city");
      return;
    }

    // 9. Country
    if (cityCtrl.text.trim().isEmpty) {
      scrollToKey(cityKey);
      CustomSnackBar.showError(message: "Please enter country");
      return;
    }

    // 10. Village
    if (villageCtrl.text.trim().isEmpty) {
      scrollToKey(villageKey);
      CustomSnackBar.showError(message: "Please enter village");
      return;
    }

    // 11. User Type
    final userTypeError = FormValidator.emptycheck(userTypeCtrl.text, "user_type".tr);
    if (userTypeError != null) {
      scrollToKey(userTypeKey);
      CustomSnackBar.showError(message: userTypeError);
      return;
    }

    // 12. Well Known Mali Person Name
    final personNameError = FormValidator.emptycheck(respectedPersonNameCtrl.text, "person_name".tr);
    if (personNameError != null) {
      scrollToKey(respectedPersonNameKey);
      CustomSnackBar.showError(message: personNameError);
      return;
    }

    // 13. Well Known Mali Person Mobile
    final personMobileError = FormValidator.mobile(respectedPersonMobileCtrl.text);
    if (personMobileError != null) {
      scrollToKey(respectedPersonMobileKey);
      CustomSnackBar.showError(message: personMobileError);
      return;
    }

    // 14. Password
    if (passwordCtrl.text.isEmpty) {
      scrollToKey(passwordKey);
      CustomSnackBar.showError(message: "Please enter password");
      return;
    }

    // 15. Confirm Password
    if (confirmPasswordCtrl.text.isEmpty) {
      scrollToKey(confirmPasswordKey);
      CustomSnackBar.showError(message: "confirm_password_required".tr);
      return;
    }
    if (passwordCtrl.text != confirmPasswordCtrl.text) {
      scrollToKey(confirmPasswordKey);
      CustomSnackBar.showError(
        message: "passwords_do_not_match".tr.isNotEmpty
            ? "passwords_do_not_match".tr
            : "Passwords do not match",
      );
      return;
    }

    // 16. Terms & Conditions, Privacy Policy and Mali Community Acceptance
    if (!isAcceptedTerms.value) {
      termsError.value = true;
      scrollToKey(termsKey);
      CustomSnackBar.showError(
        message: "reg_terms_and_privacy_required".tr,
      );
      return;
    }

    // General fallback
    if (!isFormValid) {
      CustomSnackBar.showError(message: "Please check the highlighted fields");
      return;
    }

    isLoading.value = true;

    try {
      // Get combined name from NameFieldComponent
      final combinedName = nameFieldKey.currentState?.getCombinedName() ?? '';
      
      // Get combined phone from PhoneFieldComponent
      final combinedPhone = phoneFieldKey.currentState?.getCombinedPhone() ?? '';

      // Fetch current location
      final location = await LocationHelper.getCurrentLocation();

      int? calculatedAge;
      if (selectedBirthDate.value != null) {
        final currentDate = DateTime.now();
        calculatedAge = currentDate.year - selectedBirthDate.value!.year;
        if (currentDate.month < selectedBirthDate.value!.month ||
            (currentDate.month == selectedBirthDate.value!.month && currentDate.day < selectedBirthDate.value!.day)) {
          calculatedAge--;
        }
      }

      final reqModel = ReqRegisterModel(
        name: combinedName,
        email: emailCtrl.text.trim(),
        dob: ageCtrl.text.trim(),
        age: calculatedAge,
        phone: combinedPhone,
        occupation: occupationCtrl.text.trim(),
        reffralCode: referralCtrl.text.trim().isEmpty ? null : referralCtrl.text.trim(),
        address: addressCtrl.text.trim(),
        nearbyLocation: nearbyLocationCtrl.text.trim(),
        pincode: pinCodeCtrl.text.trim(),
        roadNumber: roadNumberCtrl.text.trim(),
        state: stateCtrl.text.trim(),
        city: cityCtrl.text.trim(),
        sector: sectorCtrl.text.trim(),
        district: districtCtrl.text.trim(),
        destination: destinationCtrl.text.trim(),
        village: villageCtrl.text.trim(),
        password: passwordCtrl.text.trim(),
        passwordConfirmation: confirmPasswordCtrl.text.trim(),
        userType: _getApiUserType(userTypeCtrl.text.trim()),
        castCertificate: casteCertificatePath.value.isNotEmpty ? casteCertificatePath.value : null,
        termCondition: isAcceptedTerms.value,
        company_name: companynameCtrl.text.trim(),
        dept_name: deptCtrl.text.trim(),
        designation: designationCtrl.text.trim(),
        latitude: selectedLatitude.value ?? location?['latitude'],
        longitude: selectedLongitude.value ?? location?['longitude'],
        respectedPersonName: respectedPersonNameCtrl.text.trim(),
        respectedPersonMobileNumber: respectedPersonMobileCtrl.text.trim(),
      );

      final response = await registerUseCase(reqModel);

      print("registerresponse : " + response.toString());

      if (response.success == true ||
          response.message == "User registered successfully" ||
          (response.messageString?.toLowerCase().contains("registered") ?? false)) {

        // Save referral_code to SharedPreferences
        final refCode = response.data?.referralCode ??
            response.data?.user?.reffralCode ??
            referralCtrl.text.trim();
        if (refCode.isNotEmpty) {
          await SharedPrefs.setString(AppConstants.referralCodePref, refCode);
          debugPrint("DEBUG_REGISTER: Saved referral_code to SharedPreferences: $refCode");
        }
        await SharedPrefs.remove(AppConstants.pendingReferralCodePref);

        // Save token if available
        final hasToken =
            response.data?.token != null && response.data!.token!.isNotEmpty;
        if (hasToken) {
          await TokenManager.saveToken(response.data!.token!);
          await SharedPrefs.setBool(AppConstants.isLoggedInPref, true);
        }

        // Save user data if available
        if (response.data?.user != null) {
          final user = response.data!.user!;
          await SharedPrefs.setString(
            AppConstants.userDataPref,
            jsonEncode(user.toJson()),
          );
          if (user.userType != null && user.userType!.isNotEmpty) {
            await SharedPrefs.setString(
                AppConstants.userTypePref, user.userType!);
          }
          if (Get.isRegistered<AuthService>()) {
            final authService = Get.find<AuthService>();
            if (hasToken) {
              authService.isLoggedIn.value = true;
              await authService.refreshProfile();
            }
          }
        }

        CustomSnackBar.showSuccess(
          message: response.messageString ?? "Registration completed successfully",
        );

        await Future.delayed(const Duration(milliseconds: 800));
        if (hasToken) {
          Get.offAllNamed(AppRoutes.dashboard);
        } else {
          Get.offAllNamed(AppRoutes.login);
        }
      } else {
        CustomSnackBar.showError(
            message: response.messageString ?? "Registration failed");
      }
    } catch (e) {
      debugPrint("Registration error: $e");
      CustomSnackBar.showError(
          message: "Registration failed: ${e.toString()}");
    } finally {
      isLoading.value = false;
    }
  }

  /// CLEANUP
  @override
  void onClose() {
    nameCtrl.dispose();
    emailCtrl.dispose();
    ageCtrl.dispose();
    mobileCtrl.dispose();

    addressCtrl.dispose();
    nearbyLocationCtrl.dispose();
    cityCtrl.dispose();
    stateCtrl.dispose();
    pinCodeCtrl.dispose();
    districtCtrl.dispose();
    sectorCtrl.dispose();
    destinationCtrl.dispose();
    villageCtrl.dispose();
    respectedPersonNameCtrl.dispose();
    respectedPersonMobileCtrl.dispose();
    roadNumberCtrl.dispose();

    occupationCtrl.dispose();
    referralCtrl.dispose();

    passwordCtrl.dispose();
    confirmPasswordCtrl.dispose();


    pinCodeCtrl.removeListener(_onPincodeChanged);
    referralCtrl.removeListener(_onReferralCodeChanged);
    _referralDebounce?.cancel();

    super.onClose();
  }
}
