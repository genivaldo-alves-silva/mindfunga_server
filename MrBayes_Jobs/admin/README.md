# MrBayes no mindfunga

O [submit](../mrbayes.sub) usa diretamente /usr/local/libexec/mindfunga-mb-3.2.9/run.py. A pasta global contém run.py, rank.sh e o binário mb 3.2.9 MPI vinculado ao BEAGLE. Mantenha esses arquivos sob controle administrativo, executáveis e sem escrita para usuários comuns. O caminho independe do mb padrão do shell.

O administrador deve instalar o binário validado com MPI e BEAGLE e os dois scripts desta pasta no diretório indicado, com modo 755. Confira as bibliotecas com ldd e os recursos com showbeagle. Para validar, use uma pasta nova com infile.nex de teste e altere apenas a última linha do submit para `queue 2`. Com 10 CPUs, duas GPUs e memória disponíveis, confira os mapas, os dois calculadores, a sobreposição e a conclusão das duas runs por job.

Em 23/12/2026, o cluster 505 executou dois jobs concorrentes de 50 mil gerações, com 417 táxons. O primeiro usou DUAL2 CUDA-Double e o segundo CPU8 FMA. A validação foi operacional. As runs curtas não convergiram. A escolha depende da disponibilidade e não garante o menor tempo em todas as matrizes.

Em testes de 1 milhão de gerações, CUDA-Single apresentou saltos anômalos de log-verossimilhança. A causa segue em investigação. O compartilhamento das duas placas entre até quatro análises aumentou a vazão agregada em menos de 3% nessa matriz e reduziu o desempenho individual. O submit reserva as duas GPUs para uma única análise.

A rotina cobre análises novas e autocontidas. Em caso de interrupção, a criação exclusiva do diretório protege resultados anteriores e impede a retomada automática no mesmo ID. Confira os logs e preserve os checkpoints. Não altere o executável de uma análise em andamento.
