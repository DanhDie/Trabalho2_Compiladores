%{
#include "parser.tab.h"
#include <string.h>

char* strip_quotes(const char* s) {
    int len = strlen(s);
    char* result = malloc(len - 1);
    strncpy(result, s + 1, len - 2);
    result[len - 2] = '\0';
    return result;
}
%}

%option noyywrap

DIGIT    [0-9]
LETTER   [a-zA-Z_]
ALNUM    [a-zA-Z0-9_]
WS       [ \t\n\r]+

%%

{WS}                    { /* ignora whitespace */ }

"{"                     { return LBRACE; }
"}"                     { return RBRACE; }
"["                     { return LBRACKET; }
"]"                     { return RBRACKET; }
":"                     { return COLON; }
","                     { return COMMA; }

"\"agentCode\""         { return KW_AGENTCODE; }
"\"beliefs\""           { return KW_BELIEFS; }
"\"goal\""              { return KW_GOAL; }
"\"plans\""             { return KW_PLANS; }
"\"trigger\""           { return KW_TRIGGER; }
"\"ctx\""               { return KW_CTX; }
"\"body\""              { return KW_BODY; }

\"(\\.|[^"\\])*\"  {
    yylval.sval = strip_quotes(yytext);
    return STRING;
}

.   { fprintf(stderr, "Token desconhecido: %s\n", yytext); }

%%