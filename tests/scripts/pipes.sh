for i in 1 2 3; do echo $i; done | wc -l; x=$(echo hi | tr a-z A-Z); echo $x; yes | head -3
seq 100000 | sort -n | uniq | tail -1; seq 3 | tac | while read a; do echo "<$a>"; done
cat <<X
here $x
X
echo a b c | xargs -n1 echo; { echo out; echo err >&2; } 2>&1 | sort; echo hidden 2>&1 > /dev/null; ls none 2> /dev/null; echo $?
seq 1 9 | awk '{s+=$1} END{print s}'; false | true; echo $?; ! true; echo $?; (exit 7); echo $?; seq 50000 | gzip | gunzip | md5sum
echo one | cat | cat | cat | cat | cat | cat; echo $(echo $(echo $(echo nested))); seq 5 | sed -n '2,4p' | paste -sd+ | bc 2> /dev/null || expr 2 + 3 + 4
exec 5> five; echo to five >&5; exec 5>&-; cat five; exec 6< five; read line <&6; echo "read: $line"; exec 6<&-
head -c 300000 /dev/zero | md5sum; head -c 300000 /dev/zero | gzip -c | wc -c; seq 200000 | (head -1 > /dev/null; echo closed)
