{% macro mac(idx, scalar, acc='ACC.ADD') -%}
    MULT.RC.VE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; {{ acc }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR10 CR1 ;;
    INC LR10 127 ;;
    DEC LR3 1 ;;
spatial:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SET LR5 LR2 ; SET LR7 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
channel:
    {{ mac('LR0', 'LR1') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; INC LR7 1 ;;
    {{ mac('LR0', 'LR1') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    {% if k <= 128 %}
    INC LR1 1 ; BLT.S LR7 {{ cr.k }} channel ;;
    {% else %}
    INC LR1 1 ;;
    BEQ LR7 {{ cr.k }} finish_tile ;;
    BLT.S LR1 LR10 channel ;;
    SET LR1 CR0 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; BNE CR1 CR0 channel ;;
    {% endif %}
finish_tile:
    BLT.S LR6 {{ cr.full_tiles }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ;;
    ADD LR2 LR2 {{ cr.pitch }} ; BLT.S LR4 {{ cr.m }} spatial ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; BNE CR1 CR0 tile ;;
