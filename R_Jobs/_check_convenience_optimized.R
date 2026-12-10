#!/usr/bin/env Rscript

# Convenience otimizado - mindfunga.
# Uso: Rscript --vanilla _check_convenience_optimized.R <pasta_dados> [biblioteca_R]
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 1:2 || any(!nzchar(args))) {
  stop("Uso: Rscript --vanilla _check_convenience_optimized.R <pasta_dados> [biblioteca_R]")
}

flag <- function(name, default) {
  value <- Sys.getenv(name, unset = default)
  if (!value %in% c("0", "1")) stop(name, " deve ser 0 ou 1.")
  identical(value, "1")
}
full_report <- flag("CONVENIENCE_FULL_REPORT", "0")
make_plots <- flag("CONVENIENCE_PLOTS", "1")
load_workers <- Sys.getenv("CONVENIENCE_LOAD_WORKERS", unset = "2")
if (!load_workers %in% c("1", "2")) stop("CONVENIENCE_LOAD_WORKERS deve ser 1 ou 2.")
burnin_arg <- Sys.getenv("CONVENIENCE_BURNIN", unset = "auto")
burnin <- NULL
if (!identical(burnin_arg, "auto")) {
  burnin <- suppressWarnings(as.numeric(burnin_arg))
  if (!is.finite(burnin) || burnin <= 0 || burnin > 0.5) {
    stop("CONVENIENCE_BURNIN deve ser auto ou uma fracao > 0 e <= 0.5.")
  }
}

# Selecionar a biblioteca compartilhada versionada, sem substituir o pacote original.
lib <- if (length(args) == 2L) args[2] else "/opt/mindfunga/R/convenience-1.0.0.9007"
lib <- normalizePath(path.expand(lib), mustWork = TRUE)
.libPaths(c(lib, .Library.site, .Library))
library(convenience, lib.loc = lib)
stopifnot(as.character(packageVersion("convenience")) == "1.0.0.9007",
          identical(normalizePath(find.package("convenience")),
                    normalizePath(file.path(lib, "convenience"))))
if (.Platform$OS.type != "unix" || interactive()) {
  stop("O launcher dual8 requer Rscript nao interativo em Unix.")
}
stopifnot(identical(Sys.setlocale("LC_COLLATE", "C"), "C"))
options(convenience.load_workers = as.integer(load_workers),
        convenience.run_workers = 2L,
        convenience.ess_workers = 8L)
ns <- asNamespace("convenience")
if (!isTRUE(get(".hash_supported", ns, inherits = FALSE)()) ||
    !isTRUE(get(".literal_nexus_supported", ns, inherits = FALSE)())) {
  stop("Contrato homologado de ape/locale nao atendido. Consulte a administracao.")
}
control <- if (is.null(burnin)) convenience::makeControl() else
  convenience::makeControl(burnin = burnin)
cat("Convenience:", as.character(packageVersion("convenience")), "\n")
cat("Biblioteca:", find.package("convenience"), "\n")
cat("R:", R.version.string, "| ape:", as.character(packageVersion("ape")), "\n")
cat("LC_COLLATE:", Sys.getlocale("LC_COLLATE"), "\n")
cat("Workers solicitados (load/run/ESS):", load_workers, "/ 2 / 8\n")
cat("Burn-in solicitado:", burnin_arg, "\n")
cat("Relatorio completo:", full_report, "| Graficos:", make_plots, "\n")

# Identificar os arquivos de uma unica analise MrBayes.
pasta <- normalizePath(path.expand(args[1]), mustWork = TRUE)
if (!dir.exists(pasta)) stop("A entrada nao e um diretorio.")
arquivos_p <- list.files(pasta, pattern = "\\.run[0-9]+\\.p$", full.names = TRUE)
if (!length(arquivos_p)) stop("Nenhum arquivo *.runN.p encontrado.")
prefixos <- unique(sub("\\.run[0-9]+\\.p$", "", basename(arquivos_p)))
if (length(prefixos) != 1L) stop("Multiplos prefixos: separe as analises em pastas.")
numeros_run <- as.integer(sub("^.*\\.run([0-9]+)\\.p$", "\\1", basename(arquivos_p)))
if (anyNA(numeros_run) || anyDuplicated(numeros_run)) stop("Runs invalidos ou duplicados.")
arquivos_p <- arquivos_p[order(numeros_run)]
arquivos_t <- sub("\\.p$", ".t", arquivos_p)
todos_t <- list.files(pasta, pattern = "\\.run[0-9]+\\.t$", full.names = TRUE)
if (!setequal(todos_t, arquivos_t)) stop("Pares .p/.t incompletos ou prefixos misturados.")
arquivos <- c(arquivos_p, arquivos_t)
if (length(arquivos_p) == 1L) warning("Apenas uma corrida: sem concordancia entre corridas.")
if (length(arquivos_p) != 2L) {
  message("Numero de runs diferente de 2: sem dual entre runs nem load2.")
}
info_entrada <- function() {
  x <- file.info(arquivos)
  if (anyNA(x$size) || anyNA(x$isdir) || any(x$isdir) || any(x$size <= 0) ||
      any(file.access(arquivos, 4L) != 0L)) stop("Entrada vazia, ilegivel ou invalida.")
  x[, c("size", "mtime")]
}
entrada_inicio <- info_entrada()
cat("Arquivos identificados:\n", paste(arquivos, collapse = "\n"), "\n")

# Uma pasta exclusiva por execucao, preservando os resultados antigos.
raiz <- file.path(pasta, "convenience_results_optimized")
if (!dir.exists(raiz)) dir.create(raiz, recursive = TRUE, showWarnings = FALSE)
if (!dir.exists(raiz)) stop("Nao foi possivel criar: ", raiz)
saida <- file.path(raiz, paste0(format(Sys.time(), "%Y%m%d_%H%M%S"), "_", Sys.getpid()))
if (!dir.create(saida, showWarnings = FALSE)) stop("Nao foi possivel criar: ", saida)
cat("Diretorio dos resultados:", saida, "\n")
write.table(data.frame(arquivo = arquivos, entrada_inicio, row.names = NULL),
            file.path(saida, "entradas.tsv"), sep = "\t", row.names = FALSE, quote = TRUE)
writeLines(c(capture.output(sessionInfo()),
             paste("LC_COLLATE:", Sys.getlocale("LC_COLLATE")),
             paste("Burn-in solicitado:", burnin_arg),
             paste("Workers solicitados load/run/ESS:", load_workers, "2 8")),
           file.path(saida, "sessao.txt"))

# Diagnostico.
cat("Iniciando diagnostico de convergencia...\n")
inicio <- proc.time()[["elapsed"]]
resultado <- checkConvergence(list_files = arquivos, format = "mb", control = control)
tempo_diagnostico <- proc.time()[["elapsed"]] - inicio
cat("Tempo do diagnostico (s):", tempo_diagnostico, "\n")
if (!identical(entrada_inicio, info_entrada())) {
  stop("Tamanho ou mtime de entrada mudou durante o diagnostico; use arquivos estaveis.")
}

# Exportacoes; RDS primeiro, para permitir recuperar relatorios sem recalcular.
inicio <- proc.time()[["elapsed"]]
saveRDS(resultado, file.path(saida, "resultado.rds"))
capture.output(print(resultado), file = file.path(saida, "resumo.txt"))
if (full_report) cat(resultado$message_complete, file = file.path(saida, "resumo_completo.txt"))
printTableContinuous(resultado, filename = file.path(saida, "parametros.csv"))
printTableSplits(resultado, filename = file.path(saida, "splits.csv"))
if (length(arquivos_p) > 1L) {
  printTableSplits(resultado, splits_per_run = TRUE,
                   filename = file.path(saida, "splits_por_run.csv"))
}
if (!is.null(resultado$failed)) {
  capture.output(print(resultado$failed), print(resultado$failed_names),
                 file = file.path(saida, "falhas.txt"))
}
cat("Prefixo:", prefixos, "\nNumero de corridas:", length(arquivos_p),
    "\nBurn-in:", resultado$burnin, "\nConvergiu:", resultado$converged, "\n")
print(resultado)

# Graficos opcionais; falhas nas figuras nao invalidam o diagnostico.
falhas_graficos <- character()
if (make_plots) {
  graficos <- file.path(saida, "graficos")
  dir.create(graficos, showWarnings = FALSE)
  salvar_grafico <- function(nome, funcao, ...) {
    destino <- file.path(graficos, nome)
    anterior <- grDevices::dev.cur()
    tryCatch({
      funcao(resultado, filename = destino, ...)
      if (!file.exists(destino) || file.info(destino)$size == 0) stop("Arquivo nao gerado.")
      cat("Grafico salvo:", destino, "\n")
    }, error = function(e) {
      while (grDevices::dev.cur() != anterior && grDevices::dev.cur() > 1L) {
        grDevices::dev.off()
      }
      if (file.exists(destino)) unlink(destino)
      falhas_graficos <<- c(falhas_graficos, paste(nome, conditionMessage(e), sep = ": "))
      warning("Falha ao gerar ", nome, ": ", conditionMessage(e))
    })
  }
  if (!is.null(resultado$continuous_parameters$ess))
    salvar_grafico("01_ESS_continuous.pdf", convenience::plotEssContinuous, precision = 0.01)
  if (!is.null(resultado$tree_parameters$ess))
    salvar_grafico("02_ESS_splits.pdf", convenience::plotEssSplits, precision = 0.01)
  if (length(arquivos_p) >= 2L && !is.null(resultado$continuous_parameters$compare_runs))
    salvar_grafico("03_KS_runs.pdf", convenience::plotKS, precision = 0.01)
  if (length(arquivos_p) >= 2L && !is.null(resultado$tree_parameters$compare_runs))
    salvar_grafico("04_Difference_splits.pdf", convenience::plotDiffSplits, minimumESS = 625)
  if (length(arquivos_p) >= 3L && !is.null(resultado$continuous_parameters$compare_runs))
    salvar_grafico("05_KS_pairwise.pdf", convenience::plotKSPooled, precision = 0.01)
}
if (length(falhas_graficos)) writeLines(falhas_graficos, file.path(saida, "falhas_graficos.txt"))
tempo_exportacao <- proc.time()[["elapsed"]] - inicio
write.table(data.frame(versao = as.character(packageVersion("convenience")),
                       runs = length(arquivos_p), burnin_solicitado = burnin_arg,
                       burnin = resultado$burnin, converged = resultado$converged,
                       diagnostico_s = tempo_diagnostico, exportacao_s = tempo_exportacao,
                       falhas_graficos = length(falhas_graficos)),
            file.path(saida, "execucao.tsv"), sep = "\t", row.names = FALSE, quote = FALSE)
writeLines(c("Diagnostico e exportacoes obrigatorias concluidos.",
             paste("Falhas de graficos:", length(falhas_graficos)),
             paste("Convergiu:", resultado$converged)), file.path(saida, "SUCESSO.txt"))
cat("Tempo das exportacoes (s):", tempo_exportacao, "\n")
cat("[SUCESSO]", saida, "| falhas de graficos:", length(falhas_graficos), "\n")
