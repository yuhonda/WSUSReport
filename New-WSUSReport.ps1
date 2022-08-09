function IsWsusInstalled
{
    $WSUSRegPath="HKLM:\SOFTWARE\Microsoft\Update Services\Server\Setup"

    if( -not (Test-Path $WSUSRegPath )){
        return $False
    }

    $Result = (Get-ItemProperty -Path $WSUSRegPath -Name "ContentDir" -ErrorAction SilentlyContinue).'ContentDir' 

    if( $Result -eq $Null ){
        return $False
    } 

    return $True
}

function Get-Connection
{
    $SqlConnection = New-Object System.Data.SqlClient.SqlConnection
    $SqlServerName = (Get-ItemProperty -Path 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Update Services\Server\setup').SqlServerName
    $SqlDatabaseName = (Get-ItemProperty -Path 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Update Services\Server\setup').SqlDatabaseName

    if ( ($SqlServerName -eq 'MICROSOFT##WID') -or ($SqlServerName -eq 'MSSQL$MICROSOFT##SSEE') )
    {
        # WID
        $SqlConnection.ConnectionString = 'Server=np:\\.\pipe\MICROSOFT##WID\tsql\query;Database='+$SqlDatabaseName+';Integrated Security=True'
    } else {
        # SQL Server
        $SqlConnection.ConnectionString = 'Server=' + $SqlServerName + ';Database='+$SqlDatabaseName+';Trusted_Connection=True'
    }

    try
    {
       $SqlConnection.Open()
    }
    catch [System.Data.SqlClient.SqlException]
    {
       Write-Error "$_"
       Exit 2
    }
    return $SqlConnection
}

<# main #>
if (IsWSUSInstalled) {
    $SqlCommand = New-Object System.Data.SqlClient.SqlCommand
    $SqlCommand.Connection = Get-Connection
    $SqlCommand.CommandText = "
    SELECT 
    vct.Name AS ComputerName,
    vct.IPAddress AS IPAddress,
    vct.ClientVersion AS ClientVersion,
    vmu.DefaultTitle AS Title,
    CASE 
    WHEN vui.State = 0 THEN N'状態の報告なし'
    WHEN vui.State = 1 THEN N'適用なし'
    WHEN vui.State = 2 THEN N'インストールされていません'
    WHEN vui.State = 3 THEN N'ダウンロード済み'
    WHEN vui.State = 4 THEN N'インストール済み'
    WHEN vui.State = 5 THEN N'失敗'
    WHEN vui.State = 6 THEN N'再起動の保留中'
    END AS State,
    CASE 
    WHEN vua.Action = 'Install' THEN N'インストール承認'
    WHEN vua.Action = 'Uninstall' THEN N'削除の承認'    
    WHEN vua.Action = 'NotApproved' THEN N'未承認'
    ELSE N'未承認'
    END AS Action
    FROM 
    SUSDB.PUBLIC_VIEWS.vUpdate vmu
    INNER JOIN SUSDB.PUBLIC_VIEWS.vUpdateInstallationInfo vui ON vmu.UpdateID = vui.UpdateId
    INNER JOIN SUSDB.PUBLIC_VIEWS.vComputerTarget vct ON vui.ComputerTargetId = vct.ComputerTargetId
    LEFT JOIN SUSDB.PUBLIC_VIEWS.vUpdateApproval vua ON vmu.UpdateID=vua.UpdateId
    "
    try
    {
       $SqlReader = $SqlCommand.ExecuteReader()
    }
    catch [System.Data.SqlClient.SqlException]
    {
       Write-Error "$_"
       Exit 2
    }
    
    $DataHolder = @()
    
    while ($SqlReader.Read()) {
        $data = New-Object PSObject -Property @{
            "ComputerName" =$SqlReader.GetValue($SqlReader.GetOrdinal('ComputerName'))
            "IPAddress" =$SqlReader.GetValue($SqlReader.GetOrdinal('IPAddress'))
            "ClientVersion" =$SqlReader.GetValue($SqlReader.GetOrdinal('ClientVersion'))
            "Title" =$SqlReader.GetValue($SqlReader.GetOrdinal('Title'))
            "State" =$SqlReader.GetValue($SqlReader.GetOrdinal('State'))
            "Action" =$SqlReader.GetValue($SqlReader.GetOrdinal('Action'))
        }
        $DataHolder += $data | Select-Object "ComputerName","IPAddress","ClientVersion","Title","State","Action"
    }
    
    $SqlReader.Close()
    $SqlCommand.Connection.Close()
    
    if ($DataHolder) {
        $DataHolder | Select-Object "ComputerName","IPAddress","ClientVersion","Title","State","Action" | Export-Csv "WSUSReportResult.csv" -NoTypeInformation -Encoding UTF8
        $DataHolder | Select-Object "ComputerName","IPAddress","ClientVersion","Title","State","Action" | Out-GridView -Title "更新プログラムの状態レポート"
    } else {
        Write-Host "No data."
    }
} else {
    Write-Host "WSUS is not installed."
}


