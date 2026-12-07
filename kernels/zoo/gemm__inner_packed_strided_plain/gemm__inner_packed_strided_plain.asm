{% set act = act_out0 | default('identity') %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set qf = cr.qf_in0 ~ '.L' %}
{% macro store(ds, dst) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ dst }}{% endmacro %}
{% if false %}
{% set width = 2 * in0_d3 %}
{% macro weight() %}LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1{% endmacro %}
{% macro scalar() %}MULT.RC.VE LR0 LR4 0 LR0 {{ full }} {{ qf }} ; ACC.ADD{% endmacro %}
{% macro bias() %}MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qf }} ; ACC.ADD.FIRST{% endmacro %}
{% if k == 2 * width and 128 < n < 256 %}
{% macro dot(src) %}MULT.RC.VV LR0 {{ src }} 0 LR0 {{ cr.width_ds }}.L {{ qf }} ; AGG.SUM LR6 {{ cr.width_ds }}.L{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ; DEC LR5 1 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
token:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR3 CR0 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR4 LR5 ; SET LR6 LR5 ;;
    {{ bias() }} ; {{ weight() }} ;;
{% if width == 2 %}
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ;;
    {{ scalar() }} ; {{ weight() }} ; INC LR4 127 ;;
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ;;
{% else %}
first_panel:
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; BLT.S LR4 {{ cr.last_scalar }} first_panel ;;
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ;;
    {{ scalar() }} ; {{ weight() }} ; INC LR4 {{ 129 - width }} ;;
second_panel:
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; BLT.S LR4 LR15 second_panel ;;
{% endif %}
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; INC LR2 1 ; {{ store(full, 'LR2') }} ;;
    {{ bias() }} ; {{ weight() }} ;;
{% if n > 129 %}
tail_channels:
    {{ dot('R0') }} ; {{ weight() }} ; INC LR6 1 ;;
    {{ dot('R1') }} ; {{ weight() }} ; BLT.S LR6 {{ cr.tail_loop }} tail_channels ;;
{% endif %}
    {{ dot('R0') }} ; {{ weight() }} ; INC LR6 1 ;;
    {{ dot('R1') }} ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ; INC LR2 1 ; {{ store(tail, 'LR2') }} ; BLT.S LR2 {{ cr.finish_out }} token ;;
{% else %}
{% set blocks = (k + width - 1) // width %}
{% set last = (k - 1) % width + 1 %}
{% set separate_tail = n > 128 and n % 128 != 0 %}
{% macro panel(label, size, limit, more=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR4 LR9 ;;
{% if size > 1 %}
{{ label }}:
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; BLT.S LR4 {{ limit }} {{ label }} ;;
{% endif %}
{% if more %}
    {# Branch sees the pre-decrement count: two means the tail is next. #}
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; DEC LR8 1 ; BNE LR8 LR13 panel ;;
{% else %}
    {{ scalar() }} ; INC LR4 1 ;;
{% endif %}
{% endmacro %}
    DEC LR9 1 ; DEC LR7 1 ; INC LR13 2 ;;
tile:
    SET LR1 LR9 ; SET LR2 LR5 ; SET LR6 LR11 ;;
    SET LR3 LR7 ;;
row:
    {{ weight() }} ; SET LR8 {{ cr.blocks }} ;;
    {{ bias() }} ; {{ weight() }} ;;
{% if blocks > 1 %}
panel:
    {{ panel('reduction', width, cr.last_scalar, true) }}
{% endif %}
    {{ panel('reduction_tail', last, cr.last_short) }}
{% if separate_tail %}
    BEQ LR5 LR10 store_tail ;;
    {{ store(full, 'LR2') }} ; DEC LR6 1 ; SET LR12 LR3 ; B advance ;;
store_tail:
{% endif %}
    {{ store(tail, 'LR2') }} ; DEC LR6 1 ; SET LR12 LR3 ;;
advance:
    ADD LR2 LR2 {{ cr.tiles }} ; SET LR3 LR7 ; BNE LR6 CR0 row ;;
    SET LR7 LR12 ; INC LR5 1 ; BLT.S LR5 LR10 tile ;;
{% endif %}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 {{ cr.finish_out }} ;;
    DEC LR1 1 ; DEC LR10 1 ;;
row:
    SET LR8 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR8 1 ; DEC LR9 1 ;;
tile:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR7 LR4 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; SET LR11 {{ cr.blocks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR14 CR0 ; B block ;;
second_pass:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR7 LR4 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; SET LR11 {{ cr.blocks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR14 1 ;;
block:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR12 LR6 ; ADD LR13 LR6 {{ cr.last_short }} ;;
    DEC LR12 1 ; DEC LR13 2 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
inner:
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; BLT.S LR12 LR13 inner ;;
    DEC LR8 1 ; INC LR7 1 ; DEC LR11 1 ;;
    BEQ LR7 {{ cr.last_scalar }} head_end ;;
    BEQ LR6 CR0 low_end ;;
    SET LR6 CR0 ; INC LR5 1 ; B next_block ;;
low_end:
    SET LR6 {{ cr.last_short }} ; B next_block ;;
head_end:
    SET LR7 CR0 ; SET LR6 CR0 ; INC LR5 1 ;;
next_block:
    BNE LR11 CR0 block ;;
    BEQ LR14 CR0 second_pass ;;
{% if n > 128 and n % 128 != 0 %}
    BEQ LR9 CR0 odd_tail ;;
{% endif %}
    DEC LR9 1 ; {{ store(tail if n <= 128 else full, 'LR1') }} ; INC LR1 1 ; BNE LR9 CR0 tile ;;
{% if n > 128 and n % 128 != 0 %}
    B odd_next ;;
odd_tail:
    {{ store(tail, 'LR1') }} ; INC LR1 1 ;;
odd_next:
{% endif %}
    SET LR2 LR5 ; SET LR3 LR6 ; SET LR4 LR7 ;;
    DEC LR10 1 ; BNE LR10 CR0 row ;;
{% endif %}
    HALT ;;
