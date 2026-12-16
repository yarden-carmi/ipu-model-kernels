{# Per-channel affine out = in * scale + bias, one row (a pixel of 128 lanes, 64 channels active) per step.
   Scale is split: c0 (leading power of two) + c2 (remainder), in R_CYCLIC slots 0 and 128; bias in slot 256.
   Each pixel: in*c0, += in*c2, += bias*1, store. The next input row is loaded in the third word. #}
{% macro affine(next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; {{ next_load }}INC LR11 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 {{ cr.pixels }} ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR14 1 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 tail ;;
pixel:
    {{ affine('INC LR10 1 ; LD.MULT R0 LR10 ' ~ cr.in0 ~ ' ; ', 'INC LR12 1', 'BLT.S LR12 LR14 pixel') }}
tail:
    {{ affine('', 'NOP', 'NOP') }}
    HALT ;;
