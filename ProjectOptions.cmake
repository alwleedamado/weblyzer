include(cmake/SystemLink.cmake)
include(cmake/LibFuzzer.cmake)
include(CMakeDependentOption)
include(CheckCXXCompilerFlag)


include(CheckCXXSourceCompiles)


macro(weblyzer_supports_sanitizers)
  # Emscripten doesn't support sanitizers
  if(EMSCRIPTEN)
    set(SUPPORTS_UBSAN OFF)
    set(SUPPORTS_ASAN OFF)
  elseif((CMAKE_CXX_COMPILER_ID MATCHES ".*Clang.*" OR CMAKE_CXX_COMPILER_ID MATCHES ".*GNU.*") AND NOT WIN32)

    message(STATUS "Sanity checking UndefinedBehaviorSanitizer, it should be supported on this platform")
    set(TEST_PROGRAM "int main() { return 0; }")

    # Check if UndefinedBehaviorSanitizer works at link time
    set(CMAKE_REQUIRED_FLAGS "-fsanitize=undefined")
    set(CMAKE_REQUIRED_LINK_OPTIONS "-fsanitize=undefined")
    check_cxx_source_compiles("${TEST_PROGRAM}" HAS_UBSAN_LINK_SUPPORT)

    if(HAS_UBSAN_LINK_SUPPORT)
      message(STATUS "UndefinedBehaviorSanitizer is supported at both compile and link time.")
      set(SUPPORTS_UBSAN ON)
    else()
      message(WARNING "UndefinedBehaviorSanitizer is NOT supported at link time.")
      set(SUPPORTS_UBSAN OFF)
    endif()
  else()
    set(SUPPORTS_UBSAN OFF)
  endif()

  if((CMAKE_CXX_COMPILER_ID MATCHES ".*Clang.*" OR CMAKE_CXX_COMPILER_ID MATCHES ".*GNU.*") AND WIN32)
    set(SUPPORTS_ASAN OFF)
  else()
    if (NOT WIN32)
      message(STATUS "Sanity checking AddressSanitizer, it should be supported on this platform")
      set(TEST_PROGRAM "int main() { return 0; }")

      # Check if AddressSanitizer works at link time
      set(CMAKE_REQUIRED_FLAGS "-fsanitize=address")
      set(CMAKE_REQUIRED_LINK_OPTIONS "-fsanitize=address")
      check_cxx_source_compiles("${TEST_PROGRAM}" HAS_ASAN_LINK_SUPPORT)

      if(HAS_ASAN_LINK_SUPPORT)
        message(STATUS "AddressSanitizer is supported at both compile and link time.")
        set(SUPPORTS_ASAN ON)
      else()
        message(WARNING "AddressSanitizer is NOT supported at link time.")
        set(SUPPORTS_ASAN OFF)
      endif()
    else()
      set(SUPPORTS_ASAN ON)
    endif()
  endif()
endmacro()

macro(weblyzer_setup_options)
  option(weblyzer_ENABLE_HARDENING "Enable hardening" ON)
  option(weblyzer_ENABLE_COVERAGE "Enable coverage reporting" OFF)
  cmake_dependent_option(
    weblyzer_ENABLE_GLOBAL_HARDENING
    "Attempt to push hardening options to built dependencies"
    ON
    weblyzer_ENABLE_HARDENING
    OFF)

  weblyzer_supports_sanitizers()

  if(NOT PROJECT_IS_TOP_LEVEL OR weblyzer_PACKAGING_MAINTAINER_MODE)
    option(weblyzer_ENABLE_IPO "Enable IPO/LTO" OFF)
    option(weblyzer_WARNINGS_AS_ERRORS "Treat Warnings As Errors" OFF)
    option(weblyzer_ENABLE_USER_LINKER "Enable user-selected linker" OFF)
    option(weblyzer_ENABLE_SANITIZER_ADDRESS "Enable address sanitizer" OFF)
    option(weblyzer_ENABLE_SANITIZER_LEAK "Enable leak sanitizer" OFF)
    option(weblyzer_ENABLE_SANITIZER_UNDEFINED "Enable undefined sanitizer" OFF)
    option(weblyzer_ENABLE_SANITIZER_THREAD "Enable thread sanitizer" OFF)
    option(weblyzer_ENABLE_SANITIZER_MEMORY "Enable memory sanitizer" OFF)
    option(weblyzer_ENABLE_UNITY_BUILD "Enable unity builds" OFF)
    option(weblyzer_ENABLE_CLANG_TIDY "Enable clang-tidy" OFF)
    option(weblyzer_ENABLE_CPPCHECK "Enable cpp-check analysis" OFF)
    option(weblyzer_ENABLE_PCH "Enable precompiled headers" OFF)
    option(weblyzer_ENABLE_CACHE "Enable ccache" OFF)
  else()
    option(weblyzer_ENABLE_IPO "Enable IPO/LTO" ON)
    option(weblyzer_WARNINGS_AS_ERRORS "Treat Warnings As Errors" OFF)
    option(weblyzer_ENABLE_USER_LINKER "Enable user-selected linker" OFF)
    option(weblyzer_ENABLE_SANITIZER_ADDRESS "Enable address sanitizer" ${SUPPORTS_ASAN})
    option(weblyzer_ENABLE_SANITIZER_LEAK "Enable leak sanitizer" OFF)
    option(weblyzer_ENABLE_SANITIZER_UNDEFINED "Enable undefined sanitizer" ${SUPPORTS_UBSAN})
    option(weblyzer_ENABLE_SANITIZER_THREAD "Enable thread sanitizer" OFF)
    option(weblyzer_ENABLE_SANITIZER_MEMORY "Enable memory sanitizer" OFF)
    option(weblyzer_ENABLE_UNITY_BUILD "Enable unity builds" OFF)
    option(weblyzer_ENABLE_CLANG_TIDY "Enable clang-tidy" ON)
    option(weblyzer_ENABLE_CPPCHECK "Enable cpp-check analysis" ON)
    option(weblyzer_ENABLE_PCH "Enable precompiled headers" OFF)
    option(weblyzer_ENABLE_CACHE "Enable ccache" ON)
  endif()

  if(NOT PROJECT_IS_TOP_LEVEL)
    mark_as_advanced(
      weblyzer_ENABLE_IPO
      weblyzer_WARNINGS_AS_ERRORS
      weblyzer_ENABLE_USER_LINKER
      weblyzer_ENABLE_SANITIZER_ADDRESS
      weblyzer_ENABLE_SANITIZER_LEAK
      weblyzer_ENABLE_SANITIZER_UNDEFINED
      weblyzer_ENABLE_SANITIZER_THREAD
      weblyzer_ENABLE_SANITIZER_MEMORY
      weblyzer_ENABLE_UNITY_BUILD
      weblyzer_ENABLE_CLANG_TIDY
      weblyzer_ENABLE_CPPCHECK
      weblyzer_ENABLE_COVERAGE
      weblyzer_ENABLE_PCH
      weblyzer_ENABLE_CACHE)
  endif()

  weblyzer_check_libfuzzer_support(LIBFUZZER_SUPPORTED)
  if(LIBFUZZER_SUPPORTED AND (weblyzer_ENABLE_SANITIZER_ADDRESS OR weblyzer_ENABLE_SANITIZER_THREAD OR weblyzer_ENABLE_SANITIZER_UNDEFINED))
    set(DEFAULT_FUZZER ON)
  else()
    set(DEFAULT_FUZZER OFF)
  endif()

  option(weblyzer_BUILD_FUZZ_TESTS "Enable fuzz testing executable" ${DEFAULT_FUZZER})

endmacro()

macro(weblyzer_global_options)
  if(weblyzer_ENABLE_IPO)
    include(cmake/InterproceduralOptimization.cmake)
    weblyzer_enable_ipo()
  endif()

  weblyzer_supports_sanitizers()

  if(weblyzer_ENABLE_HARDENING AND weblyzer_ENABLE_GLOBAL_HARDENING)
    include(cmake/Hardening.cmake)
    if(NOT SUPPORTS_UBSAN
       OR weblyzer_ENABLE_SANITIZER_UNDEFINED
       OR weblyzer_ENABLE_SANITIZER_ADDRESS
       OR weblyzer_ENABLE_SANITIZER_THREAD
       OR weblyzer_ENABLE_SANITIZER_LEAK)
      set(ENABLE_UBSAN_MINIMAL_RUNTIME FALSE)
    else()
      set(ENABLE_UBSAN_MINIMAL_RUNTIME TRUE)
    endif()
    message("${weblyzer_ENABLE_HARDENING} ${ENABLE_UBSAN_MINIMAL_RUNTIME} ${weblyzer_ENABLE_SANITIZER_UNDEFINED}")
    weblyzer_enable_hardening(weblyzer_options ON ${ENABLE_UBSAN_MINIMAL_RUNTIME})
  endif()
endmacro()

macro(weblyzer_local_options)
  if(PROJECT_IS_TOP_LEVEL)
    include(cmake/StandardProjectSettings.cmake)
  endif()

  add_library(weblyzer_warnings INTERFACE)
  add_library(weblyzer_options INTERFACE)

  include(cmake/CompilerWarnings.cmake)
  weblyzer_set_project_warnings(
    weblyzer_warnings
    ${weblyzer_WARNINGS_AS_ERRORS}
    ""
    ""
    ""
    "")

  # Linker and sanitizers not supported in Emscripten
  if(NOT EMSCRIPTEN)
    if(weblyzer_ENABLE_USER_LINKER)
      include(cmake/Linker.cmake)
      weblyzer_configure_linker(weblyzer_options)
    endif()

    include(cmake/Sanitizers.cmake)
    weblyzer_enable_sanitizers(
      weblyzer_options
      ${weblyzer_ENABLE_SANITIZER_ADDRESS}
      ${weblyzer_ENABLE_SANITIZER_LEAK}
      ${weblyzer_ENABLE_SANITIZER_UNDEFINED}
      ${weblyzer_ENABLE_SANITIZER_THREAD}
      ${weblyzer_ENABLE_SANITIZER_MEMORY})
  endif()

  set_target_properties(weblyzer_options PROPERTIES UNITY_BUILD ${weblyzer_ENABLE_UNITY_BUILD})

  if(weblyzer_ENABLE_PCH)
    target_precompile_headers(
      weblyzer_options
      INTERFACE
      <vector>
      <string>
      <utility>)
  endif()

  if(weblyzer_ENABLE_CACHE)
    include(cmake/Cache.cmake)
    weblyzer_enable_cache()
  endif()

  include(cmake/StaticAnalyzers.cmake)
  if(weblyzer_ENABLE_CLANG_TIDY)
    weblyzer_enable_clang_tidy(weblyzer_options ${weblyzer_WARNINGS_AS_ERRORS})
  endif()

  if(weblyzer_ENABLE_CPPCHECK)
    weblyzer_enable_cppcheck(${weblyzer_WARNINGS_AS_ERRORS} "" # override cppcheck options
    )
  endif()

  if(weblyzer_ENABLE_COVERAGE)
    include(cmake/Tests.cmake)
    weblyzer_enable_coverage(weblyzer_options)
  endif()

  if(weblyzer_WARNINGS_AS_ERRORS)
    check_cxx_compiler_flag("-Wl,--fatal-warnings" LINKER_FATAL_WARNINGS)
    if(LINKER_FATAL_WARNINGS)
      # This is not working consistently, so disabling for now
      # target_link_options(weblyzer_options INTERFACE -Wl,--fatal-warnings)
    endif()
  endif()

  if(weblyzer_ENABLE_HARDENING AND NOT weblyzer_ENABLE_GLOBAL_HARDENING)
    include(cmake/Hardening.cmake)
    if(NOT SUPPORTS_UBSAN
       OR weblyzer_ENABLE_SANITIZER_UNDEFINED
       OR weblyzer_ENABLE_SANITIZER_ADDRESS
       OR weblyzer_ENABLE_SANITIZER_THREAD
       OR weblyzer_ENABLE_SANITIZER_LEAK)
      set(ENABLE_UBSAN_MINIMAL_RUNTIME FALSE)
    else()
      set(ENABLE_UBSAN_MINIMAL_RUNTIME TRUE)
    endif()
    weblyzer_enable_hardening(weblyzer_options OFF ${ENABLE_UBSAN_MINIMAL_RUNTIME})
  endif()

endmacro()
