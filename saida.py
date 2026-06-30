#--------------------------------------------------------
# Trabalho de Compiladores
# tradutor: json2maspy
#--------------------------------------------------------

from maspy import *

class Agente1(Agent):
    def __init__(self, agt_name):
        super().__init__(agt_name)
        self.add(Belief("estaChovendo"))
        self.add(Belief("naotenhoGuardaChuva"))
        self.add(Belief("tenhoProva"))
        self.add(Goal("comprarGuardaChuva"))

    @pl(gain, Goal("comprarGuardaChuva"), Belief("estaChovendo"))
    def comprarGuardaChuva_(self, src):
        self.print("sair para comprar guardachuva")
        self.print("procurar loja")
        self.print("comprar guardachuva")
        self.add(Goal("estudar"))

    @pl(gain, Goal("estudar"), Belief("tenhoProva"))
    def estudar_(self, src):
        self.send("alice", tell, Belief("convitedoBob"), "ch1")
        self.print("estudar na biblioteca")

class Agente2(Agent):
    def __init__(self, agt_name):
        super().__init__(agt_name)
        self.add(Belief("estaChovendo"))
        self.add(Belief("tenhoGuardaChuva"))
        self.add(Belief("tenhoProva"))

    @pl(gain, Belief("convitedoBob"), Belief("estaChovendo"))
    def convitedoBob_(self, src):
        self.print("posso estudar")
        self.wait(10)
        self.add(Belief("tenhoGuardaChuva"))
        self.add(Goal("estudarNaBiblioteca"))

    @pl(gain, Goal("estudarNaBiblioteca"), Belief("tenhoProva"))
    def estudarNaBiblioteca_(self, src):
        self.print("escolher caminho")
        self.print("usar guardachuva")
        self.print("ir para biblioteca")
        self.print("estudar!")

bob = Agente1("bob")
alice = Agente2("alice")
ch1 = Channel("ch1")
Admin().connect_to([bob, alice], [ch1])
Admin().start_system()
