{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.desc ~ '.L' %}
{% set sq = cr.store ~ '.H' %}
{% set width = in0_d3 %}
{% set packed = width * (128 // width) %}
{% set digits = 3 %}

{# Advance one logical scanline within the packed input. #}
{% macro next_row(phase, row, tag) %}
    INC {{ phase }} {{ width }} ;;
    BLT.S {{ phase }} {{ cr.geometry }}.H {{ tag }} ;;
    DEC {{ phase }} {{ packed }} ; INC {{ row }} 1 ;;
{{ tag }}:
{% endmacro %}

{# Each vertical tap has its own lane origin. Save its horizontal sum
   with residual digits so the channel gather need not round it to FP8. #}
{% macro horizontal(ky) %}
    BLT.S LR5 CR0 zero_{{ ky }} ;;
    BGE.S LR5 {{ cr.limits }}.L zero_{{ ky }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; B loaded_{{ ky }} ;;
zero_{{ ky }}:
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
loaded_{{ ky }}:
    SET LR2 LR0 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    DEC LR2 1 ;;
{% for tap in range(6) %}
    MULT.RC.VV LR2 R{{ tap % 2 }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD{{ '.FIRST' if tap == 0 else '' }}{% if tap < 5 or ky == 1 %} ; LD.MULT R{{ 1 - tap % 2 }} LR10 {{ cr.weights }}{% endif %} ; INC LR10 1 ;;
{% if tap % 2 == 1 and tap < 5 %}    INC LR2 1 ;;{% endif %}
{% endfor %}
{% if ky == 1 %}
{% for digit in range(2) %}
    MULT.VE LR{{ 0 if digit == 0 else 2 }} CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD{% if digit == 0 %} ; LD.MULT R1 LR10 {{ cr.weights }} ; SET LR2 {{ cr.bank }}{% endif %} ; INC LR10 1 ;;
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.partial }} LR11 ;;
{% for digit in range(digits - 1) %}
    LD.MULT R0 LR11 {{ cr.partial }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.partial }} LR11 ;;
{% endfor %}
    INC LR11 1 ;;
{% if ky != 2 %}
    INC LR5 1 ;;
    {{ next_row('LR6', 'LR7', 'tap_next_' ~ ky) }}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    SET LR14 CR0 ; SET LR13 CR0 ; DEC LR15 1 ;;
    DEC LR14 1 ; ADD LR13 LR13 {{ cr.geometry }}.H ;;
    DEC LR13 {{ width }} ; SET LR1 {{ cr.limits }}.H ;;
    DEC LR1 1 ;;
scanline:
    SET LR8 CR0 ; SET LR9 LR14 ; SET LR10 CR1 ;;
    SET LR11 CR0 ;;
channel:
    SET LR5 LR15 ; SET LR6 LR13 ; SET LR7 LR9 ;;
{% for ky in range(3) %}
    {{ horizontal(ky) }}
{% endfor %}
    ADD LR9 LR9 {{ cr.geometry }}.L ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.limits }}.H channel ;;

    SET LR7 LR13 ; SET LR6 LR13 ; SET LR4 CR0 ;;
    INC LR6 {{ width }} ;;
    BLT.S LR6 {{ cr.geometry }}.H middle_lane ;;
    DEC LR6 {{ packed }} ;;
middle_lane:
    SET LR5 LR6 ;;
    INC LR5 {{ width }} ;;
    BLT.S LR5 {{ cr.geometry }}.H pixel ;;
    DEC LR5 {{ packed }} ;;
pixel:
{% for ky in range(3) %}
    ADD LR{{ 8 + ky }} LR{{ 7 - ky }} {{ cr.bank }} ;;
{% endfor %}
    SET LR3 CR0 ; SET LR2 CR0 ;;
    DEC LR3 1 ; DEC LR2 1 ;;
    LD.MULT R0 LR3 {{ cr.partial }} ; INC LR3 1 ;;
gather:
{% for ky in range(3) %}
{% for digit in range(digits) %}
{% set bank = (ky * digits + digit) % 2 %}
    MULT.EE LR{{ 8 + ky if bank else 7 - ky }} CR1 0 LR0 {{ ds }} {{ sq }} ; AGG.SUM{{ '.FIRST' if ky == 0 and digit == 0 else '' }} LR2 {{ cr.desc }}.H ; LD.MULT R{{ 0 if ky == 2 and digit == digits - 1 else 1 - bank }} LR3 {{ cr.partial }} ; INC LR3 1 {% if ky == 2 and digit == digits - 1 %}; BLT.S LR2 LR1 gather {% endif %}{% if ky == 0 and digit == 0 %}; INC LR2 1 {% endif %};;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR4 1 ;;
    INC LR12 1 ; INC LR7 {{ stride }} ; INC LR6 {{ stride }} ;;
    INC LR5 {{ stride }} ; BLT.S LR4 {{ cr.output_loop }}.L pixel ;;

{% for step in range(stride) %}
    {{ next_row('LR13', 'LR14', 'scanline_next_' ~ step) }}
{% endfor %}
    INC LR15 {{ stride }} ;;
    BLT.S LR15 {{ cr.output_loop }}.H scanline ;;
    HALT ;;
