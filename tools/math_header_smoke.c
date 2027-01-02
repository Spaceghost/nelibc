/* C23 compilers can supply these constants in <float.h> before <math.h>. */
#include <float.h>
#include <math.h>
#include <tgmath.h>

_Static_assert(_Generic(INFINITY, float: 1, default: 0), "INFINITY has type float");
_Static_assert(_Generic(NAN, float: 1, default: 0), "NAN has type float");
_Static_assert(__builtin_isinf(INFINITY) && INFINITY > 0, "expected positive infinity");
_Static_assert(__builtin_isnan(NAN), "expected a NaN");
