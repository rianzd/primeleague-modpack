# Baixa o Minecraft 1.8.9 dos servidores da Mojang e aplica os ajustes do modpack. Roda uma vez.
$ErrorActionPreference = 'Stop'
$pasta = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$codigo = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

public static class Preparo {
    static string Hex(byte[] b) { return BitConverter.ToString(b).Replace("-", "").ToLowerInvariant(); }
    static string Sha1(string f) { using (var s = SHA1.Create()) using (var i = File.OpenRead(f)) return Hex(s.ComputeHash(i)); }

    public static string Baixar(string pasta, string lista) {
        var fila = new Queue<string[]>();
        foreach (var l in File.ReadAllLines(lista)) if (l.Length > 0) fila.Enqueue(l.Split('\t'));
        int total = fila.Count, feitos = 0; string erro = null; object trava = new object();
        var linhas = new List<Thread>();
        for (int n = 0; n < 8; n++) {
            var t = new Thread(delegate() {
                while (true) {
                    string[] a;
                    lock (trava) { if (erro != null || fila.Count == 0) return; a = fila.Dequeue(); }
                    string destino = Path.Combine(pasta, a[0].Replace('/', Path.DirectorySeparatorChar)), parte = destino + ".parte";
                    try {
                        if (!File.Exists(destino) || Sha1(destino) != a[2]) {
                            Directory.CreateDirectory(Path.GetDirectoryName(destino));
                            for (int vez = 1; ; vez++) {
                                try {
                                    using (var w = new WebClient()) w.DownloadFile(a[1], parte);
                                    if (Sha1(parte) != a[2]) throw new Exception("arquivo incompleto");
                                    break;
                                } catch (Exception) { if (vez == 4) throw; Thread.Sleep(1500 * vez); }
                            }
                            if (File.Exists(destino)) File.Delete(destino);
                            File.Move(parte, destino);
                        }
                        lock (trava) { feitos++; if (feitos % 20 == 0 || feitos == total) Console.Write("\r  " + feitos + " de " + total + " arquivos   "); }
                    } catch (Exception e) { lock (trava) erro = a[0] + ": " + e.Message; }
                }
            });
            t.Start(); linhas.Add(t);
        }
        foreach (var t in linhas) t.Join();
        Console.WriteLine();
        return erro;
    }

    public static void Montar(string original, string ajustes, string saida) {
        string parte = saida + ".parte";
        Directory.CreateDirectory(Path.GetDirectoryName(saida));
        byte[] esperado;
        using (var sha = SHA256.Create())
        using (var jogo = new ZipArchive(File.OpenRead(original), ZipArchiveMode.Read))
        using (var r = new BinaryReader(new GZipStream(File.OpenRead(ajustes), CompressionMode.Decompress), Encoding.UTF8)) {
            using (var novo = new ZipArchive(File.Create(parte), ZipArchiveMode.Create)) {
                int quantos = r.ReadInt32();
                for (int n = 0; n < quantos; n++) {
                    string nome = r.ReadString(); int trechos = r.ReadInt32(); byte[] antes;
                    using (var m = new MemoryStream()) { using (var s = jogo.GetEntry(nome).Open()) s.CopyTo(m); antes = m.ToArray(); }
                    byte[] depois = antes;
                    if (trechos >= 0) using (var m = new MemoryStream()) {
                        for (int k = 0; k < trechos; k++) {
                            int de = r.ReadInt32(), tamanho = r.ReadInt32();
                            if (de >= 0) m.Write(antes, de, tamanho);
                            else { byte[] b = r.ReadBytes(tamanho); m.Write(b, 0, b.Length); }
                        }
                        depois = m.ToArray();
                    }
                    byte[] chave = Encoding.UTF8.GetBytes(nome);
                    sha.TransformBlock(chave, 0, chave.Length, null, 0);
                    sha.TransformBlock(depois, 0, depois.Length, null, 0);
                    using (var s = novo.CreateEntry(nome, CompressionLevel.Fastest).Open()) s.Write(depois, 0, depois.Length);
                }
            }
            sha.TransformFinalBlock(new byte[0], 0, 0);
            esperado = r.ReadBytes(32);
            if (Hex(sha.Hash) != Hex(esperado)) { File.Delete(parte); throw new Exception("a montagem do jogo não conferiu"); }
        }
        if (File.Exists(saida)) File.Delete(saida);
        File.Move(parte, saida);
    }
}
'@
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    [Net.ServicePointManager]::DefaultConnectionLimit = 8
    if ($PSVersionTable.PSVersion.Major -ge 6) { Add-Type -TypeDefinition $codigo -IgnoreWarnings -WarningAction SilentlyContinue }
    else { Add-Type -TypeDefinition $codigo -ReferencedAssemblies 'System', 'System.Core', 'System.IO.Compression' }
    Write-Host 'PRIMELEAGUE - preparando o Minecraft 1.8.9'
    Write-Host 'Baixando o jogo dos servidores da Mojang (cerca de 120 MB)...'
    $erro = [Preparo]::Baixar($pasta, (Join-Path $PSScriptRoot 'arquivos.tsv'))
    if ($erro) { throw $erro }
    Write-Host 'Aplicando os ajustes do modpack...'
    $versoes = Join-Path (Join-Path $pasta 'minecraft') 'versions'
    [Preparo]::Montar((Join-Path (Join-Path $versoes '1.8.9') '1.8.9.jar'), (Join-Path $PSScriptRoot 'ajustes.bin'), (Join-Path (Join-Path $versoes '1.8.9-SteinLoader') '1.8.9-SteinLoader.jar'))
    Write-Host 'Pronto! Abra PRIMELEAGUE.exe.' -ForegroundColor Green
    exit 0
} catch {
    Write-Host ''
    Write-Host ('Não deu certo: ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Confira a internet e abra o PREPARAR de novo. Ele continua de onde parou.'
    exit 1
}
