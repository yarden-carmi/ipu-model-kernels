{% macro affine(next_load, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ next_load }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; DEC LR11 1 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 1 ; BLT.S {{ cr.pixel_end }} LR12 tail ;;
pixel:
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0 ~ ' ; INC LR11 1', 'INC LR12 1 ; BLT.S LR12 ' ~ cr.pixel_end ~ ' pixel') }}
tail:
    {{ affine('', 'INC LR6 1 ; BLT.S LR6 ' ~ cr.channel_end ~ ' channel') }}
    HALT ;;
