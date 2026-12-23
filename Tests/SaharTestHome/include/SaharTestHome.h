#ifndef SAHAR_TEST_HOME_H
#define SAHAR_TEST_HOME_H

/// Name of the environment variable the loader sets ("SAHAR_HOME").
const char *sahar_test_home_key(void);

/// The throwaway directory SAHAR_HOME was pointed at when the test bundle
/// loaded, or NULL if the loader has not run.
const char *sahar_test_home_root(void);

#endif
