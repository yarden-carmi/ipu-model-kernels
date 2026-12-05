    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; DEC LR2 1 ;;
{% if k <= 512 %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR11 128 ; INC LR12 128 ; INC LR13 192 ;;
    INC LR12 128 ; INC LR13 192 ;;
{% endif %}
row:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.weight_start }} ;;
block:
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR6 CR0 ; INC LR3 1 ;;
{% if k <= 512 %}
    SUB LR7 LR1 CR1 ;;
{% for slot in ['LR0', 'LR11', 'LR12', 'LR13'][:((k + 127) // 128)] %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ slot }} ; INC LR7 1 ;;
{% endfor %}
{% endif %}
feature:
{% if k <= 512 %}
{% macro product(slot) %}
    LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR5 1 ;;
{% endmacro %}
{% for slot in ['LR0', 'LR11', 'LR12', 'LR13'][:((k + 127) // 128)] %}
    {{ product(slot) }}
{% endfor %}
{% else %}
    SET LR7 LR1 ; SET LR8 {{ cr.chunks }} ;;
chunk:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR7 1 ; INC LR5 1 ; DEC LR8 1 ; BNE LR8 CR1 chunk ;;
{% endif %}
    INC LR6 1 ; INC LR4 1 ; BEQ LR4 {{ cr.last_n }} last_block ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR6 LR9 feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{ cr.chunks }} ;;
    INC LR10 1 ; BLT.S LR10 {{ cr.last_row }} row ;;
    HALT ;;
