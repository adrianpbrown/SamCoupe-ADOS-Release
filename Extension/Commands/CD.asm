;/------------------------------------------------------------------------------------------\
;|								CD - change the current directory							|
;|------------------------------------------------------------------------------------------|
;|	CD name						As DIR = "name": CD GAMES, CD .., CD D:\GAMES				|
;|	CD name$					In quotes if it may have a space: CD "My Games"			|
;|																							|
;| Anything starting with a quote is a string expression, anything else is the name as		|
;| typed (ADOX accepts it when the line is entered).										|
;\------------------------------------------------------------------------------------------/

							include	"ADOXAPI.asm"

							org		ADXCMD_Base
							dump	1, &0000

							dm		"ADOC"
							db		ADXAPI_VersionNumber
							ASSERT	$ == ADXCMD_Entry

							call	ADXAPI_GetChar
							cp		&22
							jr		z, @Quoted
							call	ADXAPI_ReadWord
							ld		a, b
							and		a
							ld		a, ADXERR_Nonsense			; No name
							jp		z, ADXAPI_Error
							jr		@Change
@Quoted:
							call	ADXAPI_ExpectString
@Change:
							push	hl
							push	bc
							call	ADXAPI_CheckEnd
							pop		bc
							pop		hl
							ld		a, b
							and		a
							ret		z							; CD "" changes nothing, as DIR = ""
							jp		ADXAPI_SetDir

							ASSERT	$ <= ADXCMD_End
