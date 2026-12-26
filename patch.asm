; Standalone BK3 MD+ patch: hit-scream improve + accepted Sound88 + Grand Upper tail + PSG follow.
;
; Sections: hit-scream patch; Axel hit dispatch and normal FM hit;
; Sound88 opening + byte_55908 tail; live PSG follower.

; ==================== hit-scream patch ====================

ORIGIN_PUNCH_VOICE_LEVEL              set $00026209
ORIGIN_SCREAM_VOICE_LEVEL             set $000258D1
ORIGIN_VOICE_CONFLICTION              set $001A88A4
ORIGIN_VOICE_OVERWRITE                set $001A88AE
ORIGIN_CLEAN_RETURN                   set $001A88E2
ORIGIN_RETURN_TO_DECREASE_COUNTER     set $001A88E4
ORIGIN_DELAY_COUNTDOWN                set $00FFF52A
ORIGIN_RESET_DELAY_COUNTER            set $000041FC
ORIGIN_REMOVE_CURRENT_VOICE           set $00002140

; Constants: -----------------------------------------------------------
CURRENT_VOICE_CMD:                    equ $00FFF790
NEXT_VOICE_CMD:                       equ $00FFF794
MAX_DELAY_COUNT:                      equ $9
PUNCH_21_DELAY_END_COUNT:             equ $2

; Overrides: -----------------------------------------------------------
        org     ORIGIN_RESET_DELAY_COUNTER
        move.b  #MAX_DELAY_COUNT,(ORIGIN_DELAY_COUNTDOWN).w

        org     ORIGIN_SCREAM_VOICE_LEVEL          ; F002
        dc.b    $D0

;        org     ORIGIN_PUNCH_VOICE_LEVEL
;        dc.b    $F0

        ; Call flow: 41E0 -> sub_1A8004 -> loc_1A826E, D0 has voice to play
        ;                               -> loc_1A82C4 -> loc_1A886E. Finally rts from sub_1A8004 to 41E6
        org     ORIGIN_VOICE_CONFLICTION
        jmp     CHECK_IF_SCREAM

; Enhance: ---------------------------------------------------------------
        org     $2EE600
CHECK_IF_SCREAM
        cmpi.b  #$33,D0
        beq     CHECK_PUNCH_21_COUNTER
        cmpi.b  #$12,D0
        beq     CHECK_PUNCH_21_COUNTER
        cmpi.b  #$34,D0
        beq     CHECK_PUNCH_21_COUNTER
        cmpi.b  #$4,D0
        beq     CHECK_PUNCH_21_COUNTER
COMPARE_VOICE_LEVEL
        swap    D0
        cmp.b   $10(A5),D0                         ; Play voice in D0 if its level is higher than or equal to A5. Otherwise, skip D0 voice.
        bcs.w   SKIP_VOICE_AND_CLEAN
        jmp     ORIGIN_VOICE_OVERWRITE
SKIP_VOICE_AND_CLEAN
        jmp     ORIGIN_CLEAN_RETURN

CHECK_PUNCH_21_COUNTER
        cmpi.b  #$21,$79(A6)
        bne     CHECK_DELAY_COUNTER
        cmpi.b  #PUNCH_21_DELAY_END_COUNT,(ORIGIN_DELAY_COUNTDOWN).w
        bgt     CONTINUE_DELAYING
        move.b  #1,(ORIGIN_DELAY_COUNTDOWN).w      ; Make the punch 21 "delay counter" 1 frame faster than other punch.
        jmp     DELAY_COUNTER_ENDED

CHECK_DELAY_COUNTER
        cmpi.b  #1,(ORIGIN_DELAY_COUNTDOWN).w      ; Check the "delay counter" decreased until <=1.
        ble     DELAY_COUNTER_ENDED                ; No more delay. Go to check voice level and play it if level is higher.
CONTINUE_DELAYING
        tst.l   (NEXT_VOICE_CMD)
        beq     RETURN_DECREASE_COUNTER            ; Delay the scream voice only if next voice is empty. Otherwise, remove the scream.
        lea     (CURRENT_VOICE_CMD).w,A2
        lea     (NEXT_VOICE_CMD).w,A1
        jsr     (ORIGIN_REMOVE_CURRENT_VOICE).l
        clr.l   -4(A2)
RETURN_DECREASE_COUNTER
        jmp     ORIGIN_RETURN_TO_DECREASE_COUNTER  ; Origin sub routine return to without clean D0. So the test at 41E6 will go to 4204 to decrease counter by 1.

DELAY_COUNTER_ENDED
        tst.l   (NEXT_VOICE_CMD)
        beq     COMPARE_VOICE_LEVEL
        jmp     ORIGIN_RETURN_TO_DECREASE_COUNTER  ; Leverage the existed code to decrease the counter to 0 and clean the current voice cmd.

; ===== Axel Blitz hit dispatch and normal FM hit =====
; Axel Blitz 0/1/2/3 impact sounds, ported from my SoR2 changed sources.
; A 68000 frame-call wrapper adds the live PSG white-noise follower.
; The existing FM sequencer and Z80 program are NOT modified.

AXEL_FM_TABLE           equ $1AA6E4
AXEL_FM_NORMAL_ID       equ $96
AXEL_FM_KNOCKDOWN_ID    equ $97
AXEL_FM_NORMAL_CMD      equ $00D00396 ; volume offset 0, priority D0, FM class 03
AXEL_FM_KNOCKDOWN_CMD   equ $00D00397

        org     $26210             ; sub_261DC's original jsr PlaySound
        jsr     AxelBlitzHitSound

        org     AXEL_FM_TABLE+4*AXEL_FM_NORMAL_ID
        dc.l    AxelBlitzFMNormal-AXEL_FM_TABLE
        dc.l    AxelBlitzFMKnockdown-AXEL_FM_TABLE

        org     $2EE700
AxelBlitzHitSound:
        ; sub_261DC already saves/restores d0-a6. Preserve the old command
        ; in d0 unless this is Axel and one of the four Blitz animations.
        cmpi.w  #6,$C(a0)
        bne.s   AxelBlitzPlaySound
        move.w  $E(a0),d1
        andi.w  #$FFFE,d1           ; animation low bit is facing direction
        cmpi.w  #$62,d1            ; zero-star Grand Upper
        beq.s   AxelBlitzSelectFM
        cmpi.w  #$8A,d1            ; one star
        beq.s   AxelBlitzSelectFM
        cmpi.w  #$8C,d1            ; two stars
        beq.s   AxelBlitzSelectFM
        cmpi.w  #$8E,d1            ; three stars
        bne.s   AxelBlitzPlaySound
AxelBlitzSelectFM:
        move.l  #AXEL_FM_NORMAL_CMD,d0
        btst    #6,$58(a3)         ; victim's resolved knockdown flag, NOT HP
        beq.s   AxelBlitzPlaySound
        move.l  #AXEL_FM_KNOCKDOWN_CMD,d0
AxelBlitzPlaySound:
        jmp     $4184              ; enqueue through the game's normal API

        org     $2EE800
AxelBlitzFMNormal:
        ; BK3 header: little-endian instrument offset; sequence follows.
        dc.b    (AxelBlitzNormalInstruments-AxelBlitzFMNormal)&$FF
        dc.b    (AxelBlitzNormalInstruments-AxelBlitzFMNormal)>>8
        ; SoR2 byte_55908's FM3 track. FA 26 C6 (global timer B) omitted:
        ; SFX use the frame tick, and BK3 deliberately ignores register 26.
        dc.b    $F0,0,$F1,$13,$F7,$64,$F3,0,0,$F1,$12
        dc.b    $F4,0,1,1,$9C,$FF,$C8
        ; BK3's volume-table entries 18/19 are 4/0; SoR2 uses 5/2.
        ; Override ONLY this effect's carrier TL after the normal update.
        dc.b    $FA,$4E,5
        dc.b    2,$2B,2,$10,2,0,$FD,$F0,1
        dc.b    $FA,$6E,0,$FA,$7E,0,$FA,$8E,$0F,$F1,$0F
        dc.b    $F5,9,0,1,$10,$FD,$FB,1,$F6,3,3,8,0
        dc.b    $FA,$4E,5           ; crescendo reaches volume 18 here
        dc.b    $F5,9,0,1,$10,$FD,$FB,$FF,$F6,$0F,$0F,8,0,0
AxelBlitzNormalInstruments:
        ; Both 25-byte FM instruments copied verbatim from byte_55908.
        dc.b    $6C,$60,$69,$61,$21,7,$22,0,$DF,$1F,$1F,$DF
        dc.b    $84,$84,$85,$81,4,4,4,2,$F7,$17,7,$AC,$3B
        dc.b    $0F,$0A,$0D,1,0,0,0,$10,$1F,$1F,$1F,$1F
        dc.b    $80,$80,$80,$92,0,0,0,$0F,0,0,0,$A7,$38
AxelBlitzFMNormalEnd:

        org     $2EE900
AxelBlitzFMKnockdown:
; Separate hybrid: current Sound88 opening + byte_55908's Grand Upper tail.
; Edit this section in patch.asm to change this version's knockdown sound.
; The opening is a snapshot of that source, including its $46 pitch edit.

        dc.b    (AxelBlitzKnockdownInstruments-AxelBlitzFMKnockdown)&$FF
        dc.b    (AxelBlitzKnockdownInstruments-AxelBlitzFMKnockdown)>>8
        dc.b    $F0,1,$F1,$13,$F7,$B4,$F6,0,0
        dc.b    $F4,0,1,1,$70,$FF,$FA,$F1,$12,$F2,$70,$FE,0
        dc.b    $FA,$4E,5          ; SoR2 volume-18 carrier correction
        dc.b    1,$12,$FD,$F1,$13
        dc.b    $FA,$4E,2          ; SoR2 volume-19 carrier correction
        dc.b    1,$46,$FD,2,$32,$FD,1,$26,$FD,2,$12,$FD

AxelSound88GrandUpperTail:
        ; Replaces Sound88 from F0,1,F1,11,1,34,1,22,FD,F1,11 to stop.
        ; Donor starts F0,1,FA,6E,0,FA,7E,0,FA,8E,... through its stop.
        ; Donor instrument 1 is moved to slot 2 so the opening keeps its
        ; original Sound88 instrument 1. Incoming pitch/modulation state
        ; is intentionally retained: only the requested tail is spliced.
        dc.b    $F0,2
        dc.b    $FA,$6E,0,$FA,$7E,0,$FA,$8E,$0F,$F1,$10
        dc.b    $F5,9,0,1,$10,$FD,$FB,1,$F6,3,3,8,0
        dc.b    $FA,$4E,5          ; crescendo reaches SoR2 volume 18
        dc.b    $F5,9,0,1,$10,$FD,$FB,$FF,$F6,$0F,$0F,8,0,0

AxelBlitzKnockdownInstruments:
        ; Slots 0/1: Sound88 instruments, unchanged.
        dc.b    $6A,$60,$69,$61,$21,7,$22,0,$DF,$1F,$1F,$DF
        dc.b    $80,$80,$80,$80,0,0,0,0,0,0,0,0,$3B
        dc.b    $6A,$60,$69,$61,$21,7,$22,0,$DF,$1F,$1F,$DF
        dc.b    $80,$84,$85,$81,0,4,4,2,7,$17,7,$AC,$3B
AxelGrandUpperTailInstrument:
        ; Slot 2: byte_55908's second 25-byte FM instrument, verbatim.
        dc.b    $0F,$0A,$0D,1,0,0,0,$10,$1F,$1F,$1F,$1F
        dc.b    $80,$80,$80,$92,0,0,0,$0F,0,0,0,$A7,$38
AxelBlitzFMKnockdownEnd:

; ===== Live PSG white-noise follower =====
; Sound88 PSG follower, merged from axel_psg_sound88_follow.asm.
; Follow the FM3 track's software volume after each native FM tick, then let
; the native PSG sequencer emit the corresponding volume in that same tick.
; No Z80 edits, new RAM, or changes to the existing hook locations.

AxelSound88Start        equ AxelBlitzFMKnockdown+2
AxelSound88End          equ AxelBlitzKnockdownInstruments
AxelPSGCommand         equ $00000498

        org     AXEL_FM_TABLE+4*$98
        dc.l    AxelPSGFollowNoise-AXEL_FM_TABLE
        org     $1A81BA
        jsr     AxelFM3WithPSGFollow
        nop
        nop
        org     $1A86D0
        jsr     AxelPSGFollowReplaceSequence

        org     $2EEA00
AxelFM3WithPSGFollow:
        moveq   #0,d0
        btst    #0,$C(a5)           ; protect original BGM/fallback
        beq.s   AxelFollowSaveTrigger
        btst    #4,0(a6)
        bne.s   AxelFollowSaveTrigger
        cmpi.l  #AxelSound88Start,2(a6)
        bne.s   AxelFollowSaveTrigger
        btst    #4,($FFA55C).l
        bne.s   AxelFollowTrigger
        ; Retrigger only our own PSG layer; do not steal another effect.
        cmpi.l  #AxelPSGFollowNoise,($FFA55E).l
        blo.s   AxelFollowSaveTrigger
        cmpi.l  #AxelPSGFollowNoiseEnd,($FFA55E).l
        bhs.s   AxelFollowSaveTrigger
AxelFollowTrigger:
        moveq   #1,d0
AxelFollowSaveTrigger:
        move.w  d0,-(sp)
        jsr     $1A8B14            ; unchanged native FM3 sequencer
        tst.w   (sp)+
        beq.s   AxelFollowUpdate
        move.l  #AxelPSGCommand,d0
        jsr     $1A826E            ; native PSG loader preserves d1-a6
AxelFollowUpdate:
        bsr.w   AxelUpdatePSGFollow
        lea     ($C00011).l,a3      ; original displaced instruction
        rts

        org     $2EEA80
AxelPSGFollowReplaceSequence:
        btst    #4,0(a6)
        bne.s   AxelFollowSetSequence
        cmpi.l  #AxelPSGFollowNoise,2(a6)
        blo.s   AxelFollowSetSequence
        cmpi.l  #AxelPSGFollowNoiseEnd,2(a6)
        bhs.s   AxelFollowSetSequence
        move.b  #$FF,($C00011).l   ; mute our tail before a PSG replacement
AxelFollowSetSequence:
        adda.l  d1,a0
        move.l  a0,2(a6)
        rts

        org     $2EEB00
AxelPSGFollowNoise:
        dc.b    $F7,1,$F8,$0B      ; same fixed-rate white noise as short burst
        ; The follower rewinds to this tied note while FM3 remains active.
        ; No fixed tick count: edited Sound88 durations are followed live.
AxelPSGFollowTick:
        dc.b    1,$40,$FD
AxelPSGFollowStop:
        dc.b    $F7,8,0            ; explicit mute, then release the native slot
AxelPSGFollowNoiseEnd:

AxelPSGFollowVolumes:
        ; Indexed by FM track level 0..19. Map its 52 TL-step range onto
        ; PSG levels 1..10; keep the same peak level 10 as the louder burst.
        ; volume = 10 - round(9 * (carrier_TL - 2) / 52).
        ; TL values 18/19 use the Sound88-local SoR2 corrections (5 and 2).
        ; This preserves fade-step timing, with a compressed/quantized range
        ; so even the quiet final FM ticks retain an audible PSG tail.
        dc.b    1,2,2,3,3,3,4,4,5,5,6,6,7,7,8,8,9,9,9,10

        org     $2EEB40
AxelUpdatePSGFollow:
        btst    #4,($FFA55C).l
        bne.s   AxelFollowReturn
        cmpi.l  #AxelPSGFollowNoise,($FFA55E).l
        blo.s   AxelFollowReturn
        cmpi.l  #AxelPSGFollowNoiseEnd,($FFA55E).l
        bhs.s   AxelFollowReturn
        ; End immediately if FM3 stopped or was replaced by another effect.
        btst    #4,0(a6)
        bne.s   AxelFollowStopNow
        cmpi.l  #AxelSound88Start,2(a6)
        blo.s   AxelFollowStopNow
        cmpi.l  #AxelSound88End,2(a6)
        bhs.s   AxelFollowStopNow
        ; Do not skip the noise-mode setup on the first tick. Subsequently
        ; replay only the note, without resetting the noise generator.
        cmpi.l  #AxelPSGFollowNoise,($FFA55E).l
        beq.s   AxelFollowReadVolume
        move.l  #AxelPSGFollowTick,($FFA55E).l
AxelFollowReadVolume:
        moveq   #0,d0
        move.b  $16(a6),d0
        cmpi.w  #19,d0
        bls.s   AxelFollowMapVolume
        moveq   #19,d0
AxelFollowMapVolume:
        lea     AxelPSGFollowVolumes(pc),a0
        move.b  (a0,d0.w),d0
        move.b  d0,($FFA572).l     ; PSG level, native track offset $16
        eori.b  #$F,d0
        move.b  d0,($FFA571).l     ; native PSG attenuation, offset $15
AxelFollowReturn:
        rts
AxelFollowStopNow:
        move.l  #AxelPSGFollowStop,($FFA55E).l
        move.w  #$0101,($FFA562).l ; process explicit mute on this PSG tick
        rts
