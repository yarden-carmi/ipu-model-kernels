{% macro load_coeff() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro digits(scalar, first=false) %}
    {{ load_coeff() }} ;;
    {{ mac(scalar, first) }} ; {{ load_coeff() }} ;;
    {{ mac(scalar) }} ; {{ load_coeff() }} ;;
    {{ mac(scalar) }} ;;
{% endmacro %}
{% macro channel_step(last=false) %}
    {{ load_coeff() }} ; ADD LR2 LR2 {{ cr.block_last_row }} ;;
    {{ mac('LR11') }} ; {{ load_coeff() }} ;;
    {{ mac('LR11') }} ; {{ load_coeff() }} ;;
    {{ mac('LR11') }}{% if not last %} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR7 {{ cr.last }} ; SET LR12 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 LR14 ;;
    {{ digits('CR1', true) }}
{% if k <= 32 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for i in range(k) %}
    {{ channel_step(loop.last) }}
{% endfor %}
{% else %}
channel:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    ADD LR2 LR2 {{ cr.block_last_row }} ;;
    {{ digits('LR11') }}
    DEC LR9 1 ;;
    BNE LR9 CR0 channel ;;
{% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    INC LR11 1 ; INC LR13 1 ;;
    BNE LR11 {{ cr.width }} no_row_step ;;
    SET LR11 CR0 ; INC LR8 1 ;;
no_row_step:
    BNE LR13 {{ cr.block_last_lane }} no_group_step ;;
    SET LR13 CR0 ; SET LR11 CR0 ;;
{% if (2 * in0_d3) % 128 != 0 %}
    INC LR8 1 ;;
{% endif %}
no_group_step:
    DEC LR7 1 ;;
    BNE LR7 CR0 same_batch ;;
    ADD LR12 LR12 {{ cr.chunks }} ; SET LR7 {{ cr.last }} ;;
    SET LR8 LR12 ; SET LR11 CR0 ; SET LR13 CR0 ;;
same_batch:
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
