{# First compute each width-vector, retaining a quantized residual. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 {{ in0_d0 * in0_d2 }} ;;
height:
    SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR4 1 ;;
channel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR6 CR1 ;;
    DEC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
mac_loop:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; BLT.S LR6 {{ cr.k }} mac_loop ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmpbase }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmpbase }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.resbase }} LR9 ;;
    INC LR9 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.n }} channel ;;
    ADD LR8 LR8 {{ cr.k }} ; INC LR10 1 ;;
    BLT.S LR10 LR13 height ;;
{# Gather each width column across height, first high part then residual. #}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 {{ in0_d0 }} ;;
batch:
    SET LR11 CR0 ;;
width:
    SET LR12 CR0 ;;
out_channel:
{% macro gather(label, base) %}
    SET LR2 CR0 ; SET LR3 CR0 ; ADD LR4 LR8 LR12 ;;
    SET LR5 CR0 ;;
{{ label }}:
    LD.MULT R0 LR4 {{ base }} ;;
    MULT.EE LR11 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD2 1 ; ADD LR4 LR4 {{ cr.n }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d2 }} {{ label }} ;;
{% endmacro %}
    {{ gather('gather_high', cr.tmpbase) }}
    ACTIVATE.QUANTIZE identity {{ cr.heightmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    {{ gather('gather_low', cr.resbase) }}
    LD.MULT.CYCLIC LR9 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.heightmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.n }} out_channel ;;
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.out0_d3 }} width ;;
    INC LR10 1 ; ADD LR8 LR8 {{ cr.batchstride }} ;;
    BLT.S LR10 LR13 batch ;;
    HALT ;;
