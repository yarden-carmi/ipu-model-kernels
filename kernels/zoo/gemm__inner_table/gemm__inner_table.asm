{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.tail ~ '.L' %}
{% set pack = 128 %}
{% set stride = 1 %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro chunks(count, width, label) %}
    {{number('LR8', count)}}
    {{number('LR7', width - 1)}}
    ADD LR7 LR7 LR3 ;;
{{label}}_chunk:
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR6 LR3 ; INC LR9 {{stride}} ;;
    {% if width > 1 %}DEC LR6 1 ;;{% endif %}
{{label}}_lane:
    {{tap('LR6', false, ('; BLT.S LR6 LR7 ' ~ label ~ '_lane') if width > 1 else '', ('; INC LR6 1') if width > 1 else '')}}
    {% if count > 1 %}DEC LR8 1 ;; BNE LR8 CR0 {{label}}_chunk ;;{% endif %}
{% endmacro %}
{% macro tap(src, first=false, extra='', step='') %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD{{'.FIRST' if first else ''}} ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{step}} ;;
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {{extra}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
    SET LR5 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR5 {% if i %}; INC LR5 1{% endif %} ;;
    {% endfor %}
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{number('LR4', in0_d0)}}
batch:
    SET LR14 LR10 ;;
    {{number('LR15', m // in0_d0)}}
row:
    SET LR11 CR0 ; SET LR12 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ;;
    SET LR9 LR14 ;;
    DEC LR9 {{stride}} ;;
    {{tap('CR1', true)}}
    {% if k // pack %}{{chunks(k // pack, pack, 'full')}}{% endif %}
    {% if k % pack %}{{chunks(1, k % pack, 'tail')}}{% endif %}
    SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX {% if act_out0 != 'gelu' %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}}{% endif %} ;;
    {% if act_out0 == 'sigmoid' %}
    ACTIVATE.QUANTIZE identity {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    LD.MULT R0 LR2 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.fine}}.L ; ACC.SUB.FIRST ; SET LR1 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    ACTIVATE.QUANTIZE identity {{full}} {{cr.fine}}.L {{cr.tmp}} LR2 ;;
    LD.MULT R0 LR2 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.fine}}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{cr.neg}} ;;
    {% endif %}
    {% if act_out0 != 'gelu' %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.neg}} ; ACTIVATE.QUANTIZE generic {{full}} {{oq if act_out0 == 'sigmoid' else cr.fine ~ '.L'}} {{cr.tmp}} LR2 ;;
    {% for i in range(7 if act_out0 == 'sigmoid' else 31) %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR2 1 ; ACTIVATE.QUANTIZE generic {{full}} {{oq if act_out0 == 'sigmoid' else cr.fine ~ '.L'}} {{cr.tmp}} LR2 ;;
    {% endfor %}
    INC LR1 1 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
    {% for i in range(8 if act_out0 == 'sigmoid' else 32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq if act_out0 == 'sigmoid' else cr.fine ~ '.L'}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} {% if not loop.last %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0{% endif %} ;;
    {% endfor %}
    {% endif %}
    {% set activation = 'generic' if act_out0 == 'gelu' else 'identity' %}
    {% if n % 128 %}BEQ LR12 CR1 last ;;
    {% endif %}
    ACTIVATE.QUANTIZE {{activation}} {{full}} {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ; DEC LR12 1 ; BNE LR12 CR1 tile ;;
    {% if n % 128 %}B row_done ;;
last:
    ACTIVATE.QUANTIZE {{activation}} {{cr.tail}}.H {{oq}} {{cr.out0}} LR13 ; INC LR13 1 ;;
row_done:
    {% endif %}
    {{number('LR7', (in0_d2 + 127) // 128)}}
    ADD LR14 LR14 LR7 ; DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    {% if in0_d0 > 1 %}
    SET LR10 LR14 ; DEC LR4 1 ;;
    BNE LR4 CR0 batch ;;
    {% endif %}
    NOP ;; NOP ;; NOP ;; HALT ;;
