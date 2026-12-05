{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (cout + 127) // 128 %}
{% set packed = cin == 64 %}
{% set rowstep = in0_d3 // 2 if packed else in0_d3 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro pixel(parity, block) %}
    SET LR9 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% for dy in [-1,0,1] %}
{% for dx in [-1,0,1] %}
{% set tag = parity ~ '_' ~ block ~ '_' ~ (dy+1) ~ '_' ~ (dx+1) %}
{% if dy == -1 %}    BEQ LR1 CR0 skip_{{tag}} ;;{% endif %}
{% if dy == 1 %}    BEQ LR1 {{ cr.v9 }} skip_{{tag}} ;;{% endif %}
{% if dx == -1 %}    BEQ LR2 CR0 skip_{{tag}} ;;{% endif %}
{% if dx == 1 %}    BEQ LR2 {{ cr.v10 }} skip_{{tag}} ;;{% endif %}
    SET LR6 LR3 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {{ offset('LR6', dy * rowstep + ((parity + dx) // 2 if packed else dx)) }}
{% if packed and (parity + dx) % 2 %}    INC LR8 64 ;;{% endif %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
ic_{{tag}}:
    MULT.RC.VE LR9 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ;;
    MULT.RC.VE LR9 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR8 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR9 ; BLT.S LR7 {{ cr.v11 }} ic_{{tag}} ;;
    B end_{{tag}} ;;
skip_{{tag}}:
    {{ offset('LR5', 3 * cin) }}
end_{{tag}}:
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ (cr.tail if block == ob - 1 else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
y_loop:
    SET LR2 CR0 ;;
x_loop:
    SET LR5 CR0 ;;
{% for b in range(ob) %}    {{ pixel(0,b) }}{% endfor %}
    INC LR2 1 ;;
{% if not packed %}    INC LR3 1 ;;{% endif %}
    SET LR5 CR0 ;;
{% for b in range(ob) %}    {{ pixel(1,b) }}{% endfor %}
    INC LR2 1 ; INC LR3 1 ; BLT.S LR2 {{ cr.v10 }} x_loop ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.v9 }} y_loop ;;
    HALT ;;
