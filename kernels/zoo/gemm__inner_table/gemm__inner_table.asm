{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% macro number(r, n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1, -1, -1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR12 CR0 ;;
    SET LR3 CR0 ;;
    SET LR13 CR0 ;;
    {{ number('LR9', (n + 127) // 128) }}
    {{ number('LR8', k) }}
row:
    SET LR2 CR0 ; SET LR4 CR0 ;;
group:
    SET LR1 LR12 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
tap:
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% for j in range(32) %}
{% if j < k %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; INC LR7 1 ;;
    INC LR10 1 ;;
    {% if j == 31 %}BEQ LR7 LR8 tap_done ;;{% endif %}
{% endif %}
{% endfor %}
    {% if k > 32 %}
    {{ number('LR11', 128) }}
    BEQ LR10 LR11 next_input ;;
    B tap ;;
next_input:
    INC LR1 1 ; SET LR10 CR0 ; B tap ;;
    {% endif %}
tap_done:
    LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE generic {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ; INC LR2 1 ;;
    INC LR3 1 ;;
    INC LR4 1 ;;
    BLT.S LR4 LR9 group ;;
    ADD LR12 LR12 {{cr.input_chunks}} ; INC LR13 1 ;;
    BLT.S LR13 {{cr.rows}} row ;;
    HALT ;;
