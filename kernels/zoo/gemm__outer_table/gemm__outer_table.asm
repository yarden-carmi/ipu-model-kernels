{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.tail ~ '.L' %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro tap(src, first=false, extra='', step='') %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD{{'.FIRST' if first else ''}} ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{step}} ;;
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{extra}} ;;
{% endmacro %}
{% macro chunks(count, width, label) %}
    {{number('LR8', count * width)}}
{{label}}_lane:
    LD.MULT R0 LR9 {{cr.in0}} ; INC LR9 {{(in0_d1 + 127) // 128}} ;;
    {{tap('LR3', false, '; BNE LR8 CR0 ' ~ label ~ '_lane', '; DEC LR8 1')}}
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR5 CR0 ;;
    DEC LR13 1 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR5 {% if i %}; INC LR5 1{% endif %} ;;
    {% endfor %}
    SET LR3 CR0 ; SET LR14 CR0 ;;
    {{number('LR4', out0_d0)}}
batch:
    {{number('LR15', out0_d1)}}
row:
    SET LR11 CR0 ; SET LR12 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ;;
    SET LR9 LR14 ;;
    DEC LR9 {{(in0_d1 + 127) // 128}} ;;
    {{tap('CR1', true)}}
    {% if k // 128 %}{{chunks(k // 128, 128, 'full')}}{% endif %}
    {% if k % 128 %}{{chunks(1, k % 128, 'tail')}}{% endif %}
    SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX {% if act_out0 not in ['gelu', 'gelu_tanh'] %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}}{% endif %} ;;
    {% if act_out0 not in ['gelu', 'gelu_tanh'] %}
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
    {% set activation = 'generic' if act_out0 in ['gelu', 'gelu_tanh'] else 'identity' %}
    {% if n % 128 %}BEQ LR12 CR1 last ;;{% endif %}
    ACTIVATE.QUANTIZE {{activation}} {{full}} {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR1 tile ;;
    {% if n % 128 %}B row_done ;;
last:
    ACTIVATE.QUANTIZE {{activation}} {{cr.tail}}.H {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ;;
row_done:
    {% endif %}
    INC LR3 1 ; DEC LR15 1 ;;
    {% if in0_d1 > 128 %}
    {{number('LR7', 128)}}
    BNE LR3 LR7 row_next ;;
    SET LR3 CR0 ; INC LR14 1 ;;
row_next:
    {% endif %}
    BNE LR15 CR0 row ;;
    {% if n % 128 == 0 and out0_d1 % 256 %}
    {{number('LR15', (256 - out0_d1 % 256) * (n // 128))}}
    SET LR1 CR1 ;; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.EE LR0 CR0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
pad:
    ACTIVATE.QUANTIZE identity {{cr.empty}}.L {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ; DEC LR15 1 ;;
    BNE LR15 CR0 pad ;;
    {% endif %}
    SET LR3 CR0 ;;
    {{number('LR7', k * ((in0_d1 + 127) // 128) - ((in0_d1 - 1) // 128))}}
    ADD LR14 LR14 LR7 ; DEC LR4 1 ;; BNE LR4 CR0 batch ;;
    NOP ;; NOP ;; NOP ;; HALT ;;
