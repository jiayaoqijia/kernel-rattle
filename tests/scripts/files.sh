echo one > a; echo two >> a; cat a | sort -r | head -1; ls -l a | cut -c1-10
mv a b; cp b c; rm b; (echo p; echo q) > d; cat d; test -f c && echo yes; [ -e b ] || echo gone
mkdir -p x/y/z; echo deep > x/y/z/f; find x | sort; cat x/y/../y/z/f; mv x w; cat w/y/z/f; ls w; rmdir w 2>&1; rm -r w; ls
cat nothing; echo "status $?"; cd nowhere; echo "status $?"; mkdir d; echo "status $?"; cat d/e; echo "status $?"; > d; wc -c < d
echo abcdef > e; dd if=e of=e bs=1 count=2 seek=4 conv=notrunc 2> /dev/null; cat e; truncate -s 3 e; od -c e; truncate -s 8 e; od -c e
seq 1 20000 > big; md5sum < big; tail -n 2 big; head -c 100000 big | tail -c 10; cp big big2; cmp big big2 && echo same; echo x >> big2; cmp big big2
chmod 644 c; ls -l c | cut -c1-10; chmod 755 c; ls -l c | cut -c1-10; stat -c '%s %F' c; pwd | sed 's/.*\///'; touch new; ls -a | sort
sed -i s/two/2/ c; cat c; grep -n 2 c; tr 0-9 a-j < c; cd ..; [ -d scripts ] && echo here
