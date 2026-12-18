if(!(Test-Path -Path "C:/byond")){
    bash tools/ci/download_byond.sh
    # A failed download or checksum must stop here, not unpack the rejected zip.
    if($LASTEXITCODE -ne 0){
        exit $LASTEXITCODE
    }
    [System.IO.Compression.ZipFile]::ExtractToDirectory("C:/byond.zip", "C:/")
    Remove-Item C:/byond.zip
}

bash tools/ci/install_node.sh
bash tools/build/build -Werror

exit $LASTEXITCODE
