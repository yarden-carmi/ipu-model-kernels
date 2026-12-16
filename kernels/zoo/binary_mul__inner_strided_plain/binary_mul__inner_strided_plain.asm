{% macro head(rc, outp) %}
    MULT.RC.VV {{ rc }} R1 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV {{ rc }} R0 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ outp }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR7 ; SET LR6 CR15 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 128 ; INC LR10 1 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; LD.MULT R1 LR11 {{ cr.const_hi }} ;;
    INC LR12 64 ; INC LR13 128 ;;
    LD.MULT R0 LR11 {{ cr.const_lo }} ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR8 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR9 ;;
    {{ head('LR0', 'LR2') }}
    {{ head('LR12', 'LR5') }}
    {{ head('LR13', 'LR6') }}
    INC LR1 2 ; INC LR10 2 ;;
    INC LR2 1 ; INC LR5 1 ; INC LR6 1 ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.last_s }} loop ;;
    HALT ;;
