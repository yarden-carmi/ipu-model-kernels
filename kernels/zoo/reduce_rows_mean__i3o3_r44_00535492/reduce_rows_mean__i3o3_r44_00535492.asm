{% set inv = cr.inv_fp32 if format == 'fp32' else cr.inv %}
{% macro reduce_next() %}
    MULT.RC.VE LR0 {{ inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.active }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.fast_spatial }} ;;
channel:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ LR4 {{ cr.spatial }} fast ;;
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.spatial }} last ;;
loop:
    MULT.RC.VE LR0 {{ inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.active }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.spatial_limit }} loop ;;
    BEQ LR0 CR0 last ;;
fast:
{% for i in range(27) %}
    {{ reduce_next() }}
{% endfor %}
last:
    MULT.RC.VE LR0 {{ inv }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.active }}.L ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} channel ;;
    HALT ;;
