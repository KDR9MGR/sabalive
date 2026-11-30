/// Build-time switches for the mock build.
///
/// While the app is a mock UI, sign-in, registration, OTP and password reset
/// accept any input (even empty fields) so every screen can be reached.
/// Set to `false` to re-enable the field validation that is already in place.
const bool kMockFreeLogin = true;
