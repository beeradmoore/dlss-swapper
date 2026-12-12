using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Serilog;

namespace DLSS_Swapper.Helpers;

internal class ManifestSigner
{
    internal string GetSignature(Stream stream, string privatePem)
    {
        if (File.Exists(privatePem) == false)
        {
            throw new Exception($"Could not find private key {privatePem}");
        }

        using (var ecdsa = ECDsa.Create(ECCurve.NamedCurves.nistP384))
        {
            var pemData = File.ReadAllText(privatePem);
            ecdsa.ImportFromPem(pemData);

            var signature = ecdsa.SignData(stream, HashAlgorithmName.SHA384);

            return Convert.ToBase64String(signature);
        }
    }

    internal async Task<bool> ValidateManifestSignatureAsync(Stream manifest)
    {
        try
        {
            using (var manifestCopy = new MemoryStream((int)manifest.Length))
            {
                // Create a copy of the original manifest stream
                manifest.Position = 0;
                await manifest.CopyToAsync(manifestCopy);
                manifest.Position = 0;
                manifestCopy.Position = 0;


                // Convert it to a string so we can find the signature
                var manifestString = string.Empty;
                using (var streamReader = new StreamReader(manifestCopy, leaveOpen: true))
                {
                    manifestString = await streamReader.ReadToEndAsync();
                }

                var signatureRegex = new Regex("\"manifest_signature_ecdsa\"\\s*:\\s*\"(?<manifest_signature_ecdsa>.*)\"");
                var match = signatureRegex.Matches(manifestString).SingleOrDefault();
                if (match is null)
                {
                    // Could not find signature in manifest, so we can't verify it.
                    return false;
                }

                // The signature is of the manifest.json where the signature is an empty string so we
                // need to remove the signature from the string
                var manifestSignature = match.Groups["manifest_signature_ecdsa"].Value;
                manifestString = manifestString.Replace(manifestSignature, string.Empty);

                // Uneascape unicode characters, these are probably just +
                manifestSignature = Regex.Unescape(manifestSignature);

                using (var memoryStream = new MemoryStream())
                {
                    var publicKey = """
                        -----BEGIN PUBLIC KEY-----
                        MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEl6eA+HFaR1AHwUH5kl05GHlJugqw
                        cMzsmfWQ/rv1zuRWbHwPuqMEc0O5TDP9fpy9WoXyPJ1nDVuO8Hrnxo18bw==
                        -----END PUBLIC KEY-----
                        """;

                    // Put our modified manifest file back into a memoryStream
                    using (var streamWriter = new StreamWriter(memoryStream, leaveOpen: true))
                    {
                        await streamWriter.WriteAsync(manifestString);
                    }

                    memoryStream.Position = 0;

                    // Verify the signature
                    using (var ecdsa = ECDsa.Create(ECCurve.NamedCurves.nistP384))
                    {
                        ecdsa.ImportFromPem(publicKey);
                        var signature = Convert.FromBase64String(manifestSignature);
                        var verify = ecdsa.VerifyData(memoryStream, signature, HashAlgorithmName.SHA384);
                        return verify;
                    }
                }
            }
        }
        catch (Exception ex)
        {
            Log.Error(ex, "Could not verify signed manifest: {0}");
            return false;
        }
    }
}
