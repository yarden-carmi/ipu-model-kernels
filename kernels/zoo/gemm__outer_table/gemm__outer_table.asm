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
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{extra}} ;;
{% endmacro %}
{% macro chunks(count, width, label) %}
    {{number('LR8', count)}}
    {{number('LR7', width - 1)}}
    ADD LR7 LR7 LR3 ;;
{{label}}_chunk:
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR6 LR3 ; INC LR9 1 ;;
    {% if width > 1 %}DEC LR6 1 ;;{% endif %}
{{label}}_lane:
    {{tap('LR6', false, ('; BLT.S LR6 LR7 ' ~ label ~ '_lane') if width > 1 else '', ('; INC LR6 1') if width > 1 else '')}}
    {% if count > 1 %}DEC LR8 1 ;; BNE LR8 CR0 {{label}}_chunk ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR5 CR0 ;;
    DEC LR13 1 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR5 {% if i %}; INC LR5 1{% endif %} ;;
    {% endfor %}
    SET LR3 CR0 ; SET LR14 CR0 ;;
    {{number('LR4', out0_d0)}}
batch:
    {{number('LR15', 1 if m == 1 else m)}}
row:
    SET LR11 CR0 ; SET LR12 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ;;
    SET LR9 LR14 ;;
    DEC LR9 1 ;;
    {{tap('CR1', true)}}
    {% if k // 128 %}{{chunks(k // 128, 128, 'full')}}{% endif %}
    {% if k % 128 %}{{chunks(1, k % 128, 'tail')}}{% endif %}
    SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX {% if act_out0 not in ['gelu', 'gelu_tanh'] %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}}{% endif %} ;;
    {% if act_out0 == 'hardsigmoid' %}
    ACTIVATE.QUANTIZE identity {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ; SET LR1 CR0 ;;
    MULT.RC.VE LR0 {{cr.negative_one}} 0 LR0 {{full}} {{cr.fine}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 {{cr.negative_one}} 0 LR0 {{full}} {{cr.fine}}.L ; ACC.ADD.FIRST ; SET LR1 CR1 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    {% endif %}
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
    ACTIVATE.QUANTIZE {{activation}} {{full}} {{cr.fine ~ '.L' if m == 1 else oq}} {{cr.result if m == 1 else cr.out0}} LR13 ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR1 tile ;;
    {% if n % 128 %}B row_done ;;
last:
    ACTIVATE.QUANTIZE {{activation}} {{cr.tail}}.H {{cr.fine ~ '.L' if m == 1 else oq}} {{cr.result if m == 1 else cr.out0}} LR13 ; INC LR13 1 ;;
row_done:
    {% endif %}
    SET LR14 LR9 ; DEC LR15 1 ;;
    INC LR14 1 ; BNE LR15 CR0 row ;;
    {% if n % 128 == 0 and out0_d1 % 256 %}
    {{number('LR15', (256 - out0_d1 % 256) * (n // 128))}}
    SET LR1 CR1 ;; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.EE LR0 CR0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
pad:
    ACTIVATE.QUANTIZE identity {{cr.empty}}.L {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ; DEC LR15 1 ;;
    BNE LR15 CR0 pad ;;
    {% endif %}
    DEC LR4 1 ;; BNE LR4 CR0 batch ;;
    {% if m == 1 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
    {{number('LR5', n)}}
    {{number('LR6', 128)}}
scatter_tile:
    LD.MULT R0 LR1 {{cr.result}} ; SET LR3 CR0 ; INC LR1 1 ;;
scatter_lane:
    MULT.EE LR3 CR1 0 LR0 {{full}} {{cr.fine}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.fine}}.H {{oq}} {{cr.out0}} LR2 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.empty}}.L {{oq}} {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 scatter_done ;;
    BLT.S LR3 LR6 scatter_lane ;;
    B scatter_tile ;;
scatter_done:
    {% endif %}
    NOP ;; NOP ;; NOP ;; HALT ;;
