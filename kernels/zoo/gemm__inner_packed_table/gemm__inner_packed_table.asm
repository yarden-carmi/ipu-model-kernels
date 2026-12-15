{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.tail ~ '.L' %}
{% set stride = 2 * ((in0_d2 * in0_d3 + 255) // 256) %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro tap(src, first=false, extra='', step='') %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD{{'.FIRST' if first else ''}} ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{step}} ;;
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{extra}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR5 CR0 ;;
    DEC LR13 1 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR5 {% if i %}; INC LR5 1{% endif %} ;;
    {% endfor %}
    SET LR10 CR0 ;;
    {{number('LR5', in0_d0)}}
batch:
    SET LR3 CR0 ;;
    {{number('LR4', in0_d2 * in0_d3)}}
    SET LR14 LR10 ;;
    {{number('LR15', in0_d2 * in0_d3)}}
row:
    SET LR11 CR0 ; SET LR12 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ;;
    SET LR9 LR14 ;;
    {{tap('CR1', true)}}
    {{number('LR8', k)}}
    {{number('LR7', stride)}}
    SUB LR9 LR9 LR7 ;;
channel:
    LD.MULT R0 LR9 {{cr.in0}} ; ADD LR9 LR9 LR7 ;;
    {{tap('LR3', false, '; DEC LR8 1 ; BNE LR8 CR1 channel')}}
    {% if act_out0 == 'hardsigmoid' %}
    {{number('LR1', 4)}}
    LD.MULT R0 LR1 {{cr.neg}} ; SET LR2 CR0 ;;
    INC LR2 32 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ; SET LR1 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{cr.fine}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ;;
    {% endif %}
    SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX {% if act_out0 not in ['gelu', 'gelu_tanh'] %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}}{% endif %} ;;
    {% if act_out0 == 'hardswish' %}
    INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ;;
    {% endif %}
    {% if act_out0 not in ['gelu', 'gelu_tanh', 'hardsigmoid', 'hardswish'] %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}} ; ACTIVATE.QUANTIZE generic {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    {% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR2 1 ; ACTIVATE.QUANTIZE generic {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    {% endfor %}
    INC LR1 1 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    {% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{cr.fine}}.L ; ACC.ADD{{'.FIRST' if loop.first else ''}} {% if not loop.last %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% set activation = 'generic' if act_out0 in ['gelu', 'gelu_tanh', 'hardsigmoid', 'hardswish'] else 'identity' %}
    {% if n % 128 %}BEQ LR12 CR1 last ;;{% endif %}
    ACTIVATE.QUANTIZE {{activation}} {{full}} {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR0 tile ;;
    {% if n % 128 %}B row_done ;;
last:
    ACTIVATE.QUANTIZE {{activation}} {{cr.tail}}.H {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ;;
row_done:
    {% endif %}
    INC LR3 1 ; DEC LR4 1 ; DEC LR15 1 ;;
    BEQ LR4 CR0 next_group ;;
    {{number('LR7', 128)}}
    BNE LR3 LR7 row_continue ;;
    SET LR3 CR0 ; INC LR14 1 ;;
row_continue:
    BNE LR15 CR0 row ;;
    B finished ;;
next_group:
    SET LR3 CR0 ;;
    {{number('LR4', in0_d2 * in0_d3)}}
    {# skip the remaining padded rows in this group #}
    {% set skip = stride - ((in0_d3 * in0_d2 - 1) // 128) %}
    {{number('LR7', skip)}}
    ADD LR14 LR14 LR7 ;;
    BNE LR15 CR0 row ;;
finished:
    {% if in0_d0 > 1 %}
    {{number('LR7', k * stride)}}
    ADD LR10 LR10 LR7 ; DEC LR5 1 ;;
    BNE LR5 CR0 batch ;;
    {% endif %}
    NOP ;; NOP ;; NOP ;; HALT ;;
