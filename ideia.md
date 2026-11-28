aplicação desktop tauri + react com versão mobile em react native (ou flutter se for mais vantajoso) com versões distribuidas via github actions, quando tem uma atualização disponível o app avisa o usuário e pergunta se ele quer atualizar com um botão do lado para atualizar.

biblioteca visual smoothui.dev

instruções para agentes: 
use como base AGENTS.md do blog "Clean Code para agentes de IA" do akitaonrails.com
cada funcionalidade nova é uma branch nova e entra via pull request, nunca via push direto na main
você nunca mergeia seu próprio PR sem verificação, para isso, inicie um subagente com a skill skeptical-pr-review em joaopedrov0/my-skills. se ele aprovar você mergeia, se ele notar necessidade de alguma alteração, você corrige o que ele pedir, manda pro PR e inicia mais um subagente, até ser aceito.
documente o visual da aplicação em um storybook js

# a aplicação em si

a aplicação permite baixar áudio (ou vídeo que será convertido para áudio de qualidade configurável) de dois lugares: youtube e google drive. no caso do youtube, provavelmente o download vai ser vídeo mesmo, que será convertido para áudio e salvo na biblioteca. no caso do drive, ele recebe um link de um vídeo (se não for um vídeo, cancela a operação), faz o download do vídeo, converte pra áudio e apaga o vídeo
todos os downloads devem ser transparentes e visíveis em algum lugar na aplicação, mesmo os temporários (vídeos que terão o áudio extraido e depois serão apagados).
é possível categorizar as entradas manualmente como música ou podcast. se a fonte tiver mais de 20 minutos de duração, é automaticamente classificada como podcast, mas pode ter essa configuração alterada posteriormente.