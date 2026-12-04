{% macro reduce(op) %}MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ op }}{% endmacro %}
{% if k == 3 and stride == 2 and padding == 1 and in0_d2 >= 4 and in0_d3 >= 4 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 %}
{% macro pixel(rows, cols) %}
    SUB LR9 LR5 CR1 ; ADD LR10 LR5 {{ cr.in0_d3 }} ;;
    SUB LR10 LR10 CR1 ;;
{% if rows == 3 %}    ADD LR11 LR10 {{ cr.in0_d3 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; INC LR9 1 ;;
{% for y in range(rows) %}
{% for x in range(cols) %}
{% if not (loop.last and y == rows - 1) %}
{% set nextptr = 'LR' ~ (9 + y + (1 if loop.last else 0)) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if y == 0 and x == 0 else '' }} ; LD.MULT.CYCLIC {{ nextptr }} {{ cr.in0 }} LR0 ; INC {{ nextptr }} 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}
{% macro output_row(rows, label) %}
    SET LR5 LR8 ;;
    {{ pixel(rows, 2) }}
    INC LR5 1 ; SET LR6 CR1 ;;
{{ label }}:
    {{ pixel(rows, 3) }}
    INC LR5 2 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d3 }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
pool_batch:
    {{ output_row(2, 'first_x') }}
    SET LR3 CR1 ; ADD LR8 LR8 {{ cr.in0_d3 }} ;;
pool_y:
    {{ output_row(3, 'interior_x') }}
    ADD LR8 LR8 {{ cr.vertical_step }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d2 }} pool_y ;;
    INC LR2 1 ; ADD LR8 LR8 {{ cr.in0_d3 }} ;;
    BLT.S LR2 {{ cr.out0_d0 }} pool_batch ;;
    HALT ;;
{% elif k == 2 and stride == 2 and padding == 0 and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
fast_y:
    SET LR4 CR0 ; SET LR5 LR1 ; ADD LR6 LR1 {{ cr.in0_d3 }} ;;
fast_x:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ reduce('.FIRST') }} ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ reduce('') }} ; INC LR5 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ reduce('') }} ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 1 ;;
    {{ reduce('') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d3 }} fast_x ;;
    ADD LR1 LR1 {{ cr.vertical_step }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d2 }} fast_y ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.out0_d0 }} fast_batch ;;
    HALT ;;
fast_batch:
    SET LR3 CR0 ; ADD LR7 LR7 LR15 ; SET LR1 LR7 ; B fast_y ;;
{% else %}
{% macro reduce_cyclic(op) %}MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ op }}{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
batch:
    SUB LR3 LR0 {{ cr.padding }} ; SET LR5 CR0 ; SET LR8 LR1 ;;
out_y:
    SUB LR4 LR0 {{ cr.padding }} ; SET LR6 CR0 ;;
    ADD LR13 LR3 {{ cr.k }} ;;
    BLT.S LR13 {{ cr.in0_d2 }} out_x ;;
    SET LR13 {{ cr.in0_d2 }} ;;
out_x:
    ADD LR14 LR4 {{ cr.k }} ;;
    BLT.S LR14 {{ cr.in0_d3 }} x_end ;;
    SET LR14 {{ cr.in0_d3 }} ;;
x_end:
    SUB LR14 LR14 CR1 ; SET LR9 LR3 ; SET LR10 LR8 ;;
    SET LR11 LR4 ;;
    BGE.S LR11 CR0 clip_top ;;
    SET LR11 CR0 ;;
clip_top:
    BGE.S LR9 CR0 seed ;;
    INC LR9 1 ; ADD LR10 LR10 {{ cr.in0_d3 }} ; BEQ LR0 CR0 clip_top ;;
seed:
    ADD LR12 LR10 LR11 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; INC LR11 1 ;;
    {{ reduce_cyclic('.FIRST') }} ; BLT.S LR14 LR11 next_y ;;
    INC LR12 1 ; B preload_x ;;
window_y:
    SET LR11 LR4 ;;
    BGE.S LR11 CR0 load_row ;;
    SET LR11 CR0 ;;
load_row:
    ADD LR12 LR10 LR11 ;;
preload_x:
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; INC LR11 1 ; BGE.S LR11 LR14 last_x ;;
window_x:
    # Consume the buffered pixel while loading the next in-bounds column.
    {{ reduce_cyclic('') }} ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; INC LR12 1 ; INC LR11 1 ; BLT.S LR11 LR14 window_x ;;
last_x:
    {{ reduce_cyclic('') }} ;;
next_y:
    INC LR9 1 ; ADD LR10 LR10 {{ cr.in0_d3 }} ;;
    BLT.S LR9 LR13 window_y ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.stride }} ;;
    BLT.S LR6 {{ cr.out0_d3 }} out_x ;;
    INC LR5 1 ; ADD LR3 LR3 {{ cr.stride }} ; ADD LR8 LR8 {{ cr.vertical_step }} ;;
    BLT.S LR5 {{ cr.out0_d2 }} out_y ;;
    INC LR2 1 ; ADD LR1 LR1 LR15 ;;
    BLT.S LR2 {{ cr.out0_d0 }} batch ;;
    HALT ;;
{% endif %}
