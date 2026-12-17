# Stack

A action composta (`action.yml`) usa Bash, `jq` e `curl`. O envio à UAZAPI
não bloqueia o workflow. O corpo da resposta é descartado e o log do envio
contém apenas a fase e o status HTTP ou o código de saída do `curl`.
Os metadados do commit são lidos dentro do passo, fora do cabeçalho de
variáveis do runner.

Os testes em `tests/*.test.sh` interceptam as chamadas HTTP e verificam o
payload e os logs sem rede nem envio.
