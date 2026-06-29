%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* ---- estruturas de dados ---- */
#define MAX_ITEMS 64
#define MAX_AGENTS 32

typedef struct {
    char *trigger;
    char *ctx;
    char *body[MAX_ITEMS];
    int   body_count;
} Plan;

typedef struct {
    char  *id;          /* ag1, ag2, ... */
    char  *name;        /* nome do agente */
    char  *beliefs[MAX_ITEMS];
    int    belief_count;
    char  *goal;
    Plan   plans[MAX_ITEMS];
    int    plan_count;
} Agent;

static Agent agents[MAX_AGENTS];
static int   agent_count = 0;

/* agente/plano sendo construído agora */
static Agent *cur_agent = NULL;
static Plan  *cur_plan  = NULL;

void yyerror(const char *s);
int  yylex(void);

/* ---- helpers de geração de código ---- */

/* remove prefixo A_/G_/B_/M_ e retorna o tipo */
typedef enum { ELEM_ACTION, ELEM_GOAL, ELEM_BELIEF, ELEM_MSG } ElemType;

ElemType classify(const char *s) {
    if (strncmp(s,"A_",2)==0) return ELEM_ACTION;
    if (strncmp(s,"G_",2)==0) return ELEM_GOAL;
    if (strncmp(s,"B_",2)==0) return ELEM_BELIEF;
    if (strncmp(s,"M_",2)==0) return ELEM_MSG;
    return ELEM_ACTION;
}

/* Faz trim in-place */
char *trim(char *s){
    while(*s==' '||*s=='\t') s++;
    char *e = s+strlen(s)-1;
    while(e>s&&(*e==' '||*e=='\t')) *e--='\0';
    return s;
}

/*
 * Determina se o trigger é um Goal ou Belief para o decorador @pl.
 * Heurística: se o trigger aparece no campo "goal" do agente → Goal, senão Belief.
 */
int trigger_is_goal(Agent *ag, const char *trigger) {
    if (ag->goal && strcmp(ag->goal, trigger)==0) return 1;
    /* também checa se algum body adiciona esse goal */
    for (int p=0; p<ag->plan_count; p++)
        for (int b=0; b<ag->plans[p].body_count; b++) {
            const char *elem = ag->plans[p].body[b];
            if (strncmp(elem,"G_",2)==0 && strcmp(elem+2, trigger)==0) return 1;
        }
    return 0;
}

/* Verifica se algum agente usa channel → precisamos emitir Channel() */
int has_channels(void) {
    for (int i=0;i<agent_count;i++)
        for (int p=0;p<agents[i].plan_count;p++)
            for (int b=0;b<agents[i].plans[p].body_count;b++)
                if (strncmp(agents[i].plans[p].body[b],"M_",2)==0) return 1;
    return 0;
}

/* Coleta todos os channels únicos */
void collect_channels(char **chs, int *nchs) {
    *nchs = 0;
    for (int i=0;i<agent_count;i++)
        for (int p=0;p<agents[i].plan_count;p++)
            for (int b=0;b<agents[i].plans[p].body_count;b++){
                const char *elem = agents[i].plans[p].body[b];
                if (strncmp(elem,"M_",2)!=0) continue;
                /* formato: M_[receiver,"knowledge","channel"] */
                char tmp[256]; strncpy(tmp,elem+2,255); tmp[255]='\0';
                /* extrai channel: último campo entre aspas */
                char *last = strrchr(tmp,'"');
                if (!last) continue;
                *last='\0';
                char *prev = strrchr(tmp,'"');
                if (!prev) continue;
                char *ch = prev+1;
                /* verifica duplicata */
                int found=0;
                for(int k=0;k<*nchs;k++) if(strcmp(chs[k],ch)==0){found=1;break;}
                if(!found){ chs[(*nchs)++]=strdup(ch); }
            }
}

/* Gera o corpo do plano */
void emit_body(FILE *out, Agent *ag, Plan *pl) {
    for (int b=0; b<pl->body_count; b++){
        char *elem = pl->body[b];
        ElemType t = classify(elem);
        const char *content = elem+2;

        if (t==ELEM_ACTION) {
            fprintf(out,"        self.print(\"%s\")\n", content);
        } else if (t==ELEM_GOAL) {
            fprintf(out,"        self.add(Goal(\"%s\"))\n", content);
        } else if (t==ELEM_BELIEF) {
            fprintf(out,"        self.wait(10)\n");
            fprintf(out,"        self.add(Belief(\"%s\"))\n", content);
        } else if (t==ELEM_MSG) {
            /* M_[receiver,"knowledge","channel"] */
            char tmp[256]; strncpy(tmp,content,255); tmp[255]='\0';
            /* remove [ e ] */
            char *inner = tmp;
            if(*inner=='[') inner++;
            char *end = strrchr(inner,']');
            if(end) *end='\0';
            /* split por vírgula */
            char *receiver = strtok(inner,",");
            char *knowledge = strtok(NULL,",");
            char *channel   = strtok(NULL,",");
            if (!receiver||!knowledge||!channel) {
                fprintf(out,"        # ERRO parse mensagem: %s\n",elem);
                continue;
            }
            /* limpa aspas */
            receiver = trim(receiver);
            knowledge = trim(knowledge);
            channel   = trim(channel);
            /* remove aspas externas */
            if(*receiver=='"')  { receiver++;  receiver[strlen(receiver)-1]='\0'; }
            if(*knowledge=='"') { knowledge++; knowledge[strlen(knowledge)-1]='\0'; }
            if(*channel=='"')   { channel++;   channel[strlen(channel)-1]='\0'; }
            /* knowledge: B_ ou G_ */
            const char *ktype = "tell";
            const char *kname = knowledge;
            char kbuf[128];
            if (strncmp(knowledge,"B_",2)==0) {
                snprintf(kbuf,127,"Belief(%s)",knowledge+2); kname=kbuf;
            } else if (strncmp(knowledge,"G_",2)==0) {
                snprintf(kbuf,127,"Goal(%s)",knowledge+2);   kname=kbuf;
            } else {
                snprintf(kbuf,127,"Belief(%s)",knowledge);   kname=kbuf;
            }
            /* nome do agente destino: procura pelo id */
            const char *recv_name = receiver;
            for(int k=0;k<agent_count;k++)
                if(strcmp(agents[k].id,receiver)==0){ recv_name=agents[k].name; break; }
            fprintf(out,"        self.send(\"%s\", %s, %s, \"%s\")\n",
                    recv_name, ktype, kname, channel);
        }
    }
}

/* Geração principal do arquivo MASPY */
void generate_maspy(FILE *out) {
    fprintf(out,"#--------------------------------------------------------\n");
    fprintf(out,"# Trabalho de Compiladores\n");
    fprintf(out,"# tradutor: json2maspy\n");
    fprintf(out,"#--------------------------------------------------------\n\n");
    fprintf(out,"from maspy import *\n\n");

    for (int i=0; i<agent_count; i++) {
        Agent *ag = &agents[i];
        int class_num = i+1;
        fprintf(out,"class Agente%d(Agent):\n", class_num);
        fprintf(out,"    def __init__(self, agt_name):\n");
        fprintf(out,"        super().__init__(agt_name)\n");
        for (int b=0; b<ag->belief_count; b++)
            fprintf(out,"        self.add(Belief(\"%s\"))\n", ag->beliefs[b]);
        if (ag->goal && strlen(trim(ag->goal))>0)
            fprintf(out,"        self.add(Goal(\"%s\"))\n", ag->goal);
        fprintf(out,"\n");

        for (int p=0; p<ag->plan_count; p++) {
            Plan *pl = &ag->plans[p];
            /* decorator */
            int trig_goal = trigger_is_goal(ag, pl->trigger);
            const char *trig_type = trig_goal ? "Goal" : "Belief";
            /* ctx */
            int ctx_is_goal = 0;
            if (pl->ctx) {
                for(int b2=0;b2<ag->belief_count;b2++)
                    if(strcmp(ag->beliefs[b2],pl->ctx)==0){ ctx_is_goal=0; break; }
            }
            fprintf(out,"    @pl(gain, %s(\"%s\"), Belief(\"%s\"))\n",
                    trig_type, pl->trigger, pl->ctx ? pl->ctx : "True");
            /* nome função = trigger */
            fprintf(out,"    def %s_(self, src):\n", pl->trigger);
            emit_body(out, ag, pl);
            fprintf(out,"\n");
        }
    }

    /* instanciação */
    for (int i=0; i<agent_count; i++)
        fprintf(out,"Agente%d(\"%s\")\n", i+1, agents[i].name);

    /* channels */
    char *chs[64]; int nchs=0;
    collect_channels(chs,&nchs);
    for(int c=0;c<nchs;c++)
        fprintf(out,"Channel(\"%s\")\n",chs[c]);

    /* Admin */
    fprintf(out,"Admin().connect_to([");
    for(int i=0;i<agent_count;i++){
        if(i) fprintf(out,", ");
        fprintf(out,"%s",agents[i].name);
    }
    fprintf(out,"]");
    if(nchs>0){
        fprintf(out,", [");
        for(int c=0;c<nchs;c++){
            if(c) fprintf(out,", ");
            fprintf(out,"%s",chs[c]);
        }
        fprintf(out,"]");
    }
    fprintf(out,")\n");
    fprintf(out,"Admin().start_system()\n");
}
%}

%union {
    char *sval;
}

%token <sval> STRING
%token KW_AGENTCODE KW_BELIEFS KW_GOAL KW_PLANS KW_TRIGGER KW_CTX KW_BODY
%token LBRACE RBRACE LBRACKET RBRACKET COLON COMMA

%%

program
    : LBRACE KW_AGENTCODE COLON agent_list RBRACE
    ;

agent_list
    : agent_entry
    | agent_list agent_entry
    ;

agent_entry
    : LBRACE agent_id COLON STRING COMMA
      KW_BELIEFS COLON LBRACKET belief_list RBRACKET COMMA
      KW_GOAL COLON STRING COMMA
      KW_PLANS COLON LBRACE plan_list RBRACE
      RBRACE
      {
          /* nome do agente já foi guardado no id, agora adiciona o nome */
          cur_agent->name = $4;
          cur_agent->goal = $13;
      }
    ;

agent_id
    : STRING
      {
          cur_agent = &agents[agent_count++];
          memset(cur_agent, 0, sizeof(Agent));
          cur_agent->id = $1;
      }
    ;

belief_list
    : /* vazio */
    | belief_items
    ;

belief_items
    : STRING
      { cur_agent->beliefs[cur_agent->belief_count++] = $1; }
    | belief_items COMMA STRING
      { cur_agent->beliefs[cur_agent->belief_count++] = $3; }
    ;

plan_list
    : plan_entry
    | plan_list plan_entry
    ;

plan_entry
    : STRING COLON LBRACE
      KW_TRIGGER COLON STRING COMMA
      KW_CTX COLON STRING COMMA
      KW_BODY COLON LBRACKET body_list RBRACKET
      RBRACE
      {
          cur_plan = &cur_agent->plans[cur_agent->plan_count++];
          memset(cur_plan, 0, sizeof(Plan));
          /* $1 = plan id (p1,p2...) ignorado */
          cur_plan->trigger = $6;
          cur_plan->ctx     = $10;
          /* body já foi populado por body_list via cur_plan */
      }
    ;

body_list
    : /* vazio */
    | body_items
    ;

body_items
    : STRING
      {
          /* cur_plan ainda não existe aqui; usamos o próximo slot */
          Plan *p = &cur_agent->plans[cur_agent->plan_count];
          p->body[p->body_count++] = $1;
      }
    | body_items COMMA STRING
      {
          Plan *p = &cur_agent->plans[cur_agent->plan_count];
          p->body[p->body_count++] = $3;
      }
    ;

%%

void yyerror(const char *s) {
    fprintf(stderr, "Erro sintático: %s\n", s);
}

int main(int argc, char *argv[]) {
    if (argc < 3) {
        fprintf(stderr, "Uso: %s <entrada.json> <saida.py>\n", argv[0]);
        return 1;
    }
    FILE *fin = fopen(argv[1], "r");
    if (!fin) { perror("Erro ao abrir entrada"); return 1; }
    extern FILE *yyin;
    yyin = fin;

    if (yyparse() != 0) {
        fprintf(stderr, "Falha no parsing.\n");
        fclose(fin);
        return 1;
    }
    fclose(fin);

    FILE *fout = fopen(argv[2], "w");
    if (!fout) { perror("Erro ao abrir saída"); return 1; }
    generate_maspy(fout);
    fclose(fout);
    printf("Arquivo gerado: %s\n", argv[2]);
    return 0;
}