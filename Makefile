CC      = gcc
CFLAGS  = -Wall -g
TARGET  = json2maspy

all: $(TARGET)

$(TARGET): parser.tab.c parser.tab.h lex.yy.c
	$(CC) $(CFLAGS) -o $@ parser.tab.c lex.yy.c -lfl

parser.tab.c parser.tab.h: parser.y
	bison -d parser.y

lex.yy.c: lexer.l parser.tab.h
	flex lexer.l

clean:
	rm -f lex.yy.c parser.tab.c parser.tab.h $(TARGET)

run: $(TARGET)
	./$(TARGET) exemplo.json saida.py