sleep 0.1; (sleep 0.2; echo later) & echo first; wait; echo done; true & wait $!; echo $?; false & wait $!; echo $?
trap 'echo bye' EXIT; trap 'echo usr1' USR1; kill -USR1 $$; echo after; sh -c 'kill -TERM $$; echo never'; echo $?; sh -c 'kill -9 $$'; echo $?
trap '' TERM; sh -c 'kill -TERM $$; echo ignored'; trap - TERM; sh -c 'trap "echo got; exit 4" INT; kill -INT $$; sleep 5'; echo $?
sleep 100 & p=$!; kill $p; wait $p; echo $?; (exit 300); echo $?; nothing; echo $?; ./none; echo $?; echo 'echo script $1 $#' > s; sh s a b; chmod 755 s; ./s c
printf '#!/bin/sh\necho "with a line: $1"\n' > t; chmod 755 t; ./t yes; chmod 644 t; ./t; echo $?; env -i A=5 sh -c 'echo $A'; A=6 sh -c 'echo $A'; echo ${#HOME}
i=0; while [ $i -lt 30 ]; do i=$((i + 1)); (exit $i); [ $? = $i ] || echo wrong; done; echo $i; timeout 0.3 sleep 5; echo $?; f() { return 9; }; f; echo $?
test $$ -gt 0 && echo number; id -u > /dev/null && echo id; uname -s; [ $(date +%s) -gt 1700000000 ] && echo now; case $(date +%Y) in 20*) echo century;; esac
time true 2> /dev/null; umask; umask 077; > secret; ls -l secret | cut -c1-10; ulimit -s; read z < /dev/null; echo "end $?"; exit 3
