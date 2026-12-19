#!/bin/sh

_FETCH=0
_GEN=0
_CHECK=0
_CLEAN=0
_DOC=0
_UTEST=0
_COVERAGE=0
_PERF=0
_PAUSE=0

end()
{
   if [ $1 -eq 1 ] ; then
      read -p "Press [Enter] key to continue..." fake
   fi
   exit $2
}

echo ${0%/*}

# ===================== Select Service =======================================
_PRESET=""
_ARGS=""
while [ $# -gt 0 ] ; do
   case "$1" in
      "--preset")
         shift
         _PRESET="$1"
         export CMAKE_PRESET="$_PRESET"
         ;;
      "--preset="*)
         _PRESET="${1#--preset=}"
         export CMAKE_PRESET="$_PRESET"
         ;;
      *)
         _ARGS="$_ARGS $1"
         ;;
   esac
   shift
done
set -- $_ARGS

# Interactive
if [ $# -eq 0 ] ; then
{
   _PAUSE=1
   echo "--------------------"
   echo "-> Select service <-"
   echo "--------------------"
   echo "[ ] - all     (fetch + gen)"
   echo "[1] - fetch   (retrieve all dependencies)"
   echo "[2] - gen     (build the target)"
   echo "[3] - check   (run cppcheck)"
   echo "[4] - doc     (generate Doxygen documentation)"
   echo "[5] - utest   (build and run unit tests)"
   echo "[6] - coverage (build and run unit tests with coverage)"
   echo "[7] - perf    (Callgrind benchmark, Linux only)"
   echo "[9] - clean"
   echo
   echo "[0] - Quit"
   echo
   
   read -p "Enter your choice: " _USRINPUT
   
   case "$_USRINPUT" in
      "0")  echo "0 -> Bye"; exit0;;
      "1")  _FETCH=1; echo "fetch";;
      "2")  _GEN=1; echo "gen";;
      "3")  _CHECK=1; echo "check";;
      "4")  _DOC=1; echo "doc";;
      "5")  _UTEST=1; echo "utest";;
      "6")  _COVERAGE=1; echo "coverage";;
      "7")  _PERF=1; echo "perf";;
      "9")  _CLEAN=1; echo "clean";;
      "")   _FETCH=1; _GEN=1; echo "all" ;;
      *)    echo "$_USRINPUT -> Bad choice -> Bye"; end $_PAUSE;;
   esac
}
# Not interactive
else
{
   for a in $* ; do
      case "$a" in
         "fetch") _FETCH=1; echo "fetch";;
         "gen")   _GEN=1; echo "gen";;
         "check") _CHECK=1; echo "check";;
         "doc")      _DOC=1; echo "doc";;
         "utest")    _UTEST=1; echo "utest";;
         "coverage") _COVERAGE=1; echo "coverage";;
         "perf")     _PERF=1; echo "perf";;
         "clean")    _CLEAN=1; echo "clean";;
         "list-presets") cmake --list-presets=all; exit $?;;
         "all")   _FETCH=1; _GEN=1; echo "all" ;;
         *)       echo "$a -> Bad choice -> Bye"; end $_PAUSE 1;;
      esac
   done
}
fi

echo ${0%/*}

# ===================== Clean ================================================
if [ $_CLEAN -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_Clean.sh ] ; then
   {
      ${0%/*}/tools/Build_Clean.sh
      if [ $? -eq 1 ] ; then
         echo "Build_Clean.sh failed !"
	      end $_PAUSE 1
      fi
   }
   fi
}
fi

# ===================== Fetch ================================================
if [ $_FETCH -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_Fetch.sh ] ; then
   {
      ${0%/*}/tools/Build_Fetch.sh
      if [ $? -eq 1 ] ; then
         echo "Build_Fetch.sh failed !"
	      end $_PAUSE 1
      fi
   }
   fi
}
fi
 
# ===================== Gen ==================================================
if [ $_GEN -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_Gen.sh ] ; then
   {
      ${0%/*}/tools/Build_Gen.sh
      if [ $? -eq 1 ] ; then
         echo "Build_Gen.sh failed !"
	      end $_PAUSE 1
      fi
   }
   fi
}
fi

# ===================== Check ================================================
if [ $_CHECK -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_Check.sh ] ; then
   {
      ${0%/*}/tools/Build_Check.sh
      if [ $? -eq 1 ] ; then
         echo "Build_Check.sh failed !"
         end $_PAUSE 1
      fi
   }
   fi
}
fi

# ===================== Doc ==================================================
if [ $_DOC -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_Doc.sh ] ; then
   {
      ${0%/*}/tools/Build_Doc.sh
      if [ $? -ne 0 ] ; then
         echo "Build_Doc.sh failed !"
         end $_PAUSE 1
      fi
   }
   fi
}
fi

# ===================== UTest ==================================================
if [ $_UTEST -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_UTest.sh ] ; then
   {
      ${0%/*}/tools/Build_UTest.sh
      if [ $? -ne 0 ] ; then
         echo "Build_UTest.sh failed !"
         end $_PAUSE 1
      fi
   }
   fi
}
fi

# ===================== Coverage ===============================================
if [ $_COVERAGE -eq 1 ] ; then
{
   if [ -f ${0%/*}/tools/Build_Coverage.sh ] ; then
   {
      ${0%/*}/tools/Build_Coverage.sh
      if [ $? -ne 0 ] ; then
         echo "Build_Coverage.sh failed !"
         end $_PAUSE 1
      fi
   }
   fi
}
fi

# ===================== Performance ===========================================
if [ $_PERF -eq 1 ] ; then
{
   if [ -f "${0%/*}/tools/Build_Perf.sh" ] ; then
   {
      sh "${0%/*}/tools/Build_Perf.sh"
      if [ $? -ne 0 ] ; then
         echo "Build_Perf.sh failed !"
         end $_PAUSE 1
      fi
   }
   fi
}
fi

end $_PAUSE 0