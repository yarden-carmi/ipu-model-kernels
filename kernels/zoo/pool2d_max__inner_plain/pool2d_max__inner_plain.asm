{# The original scalar gather, with output columns outermost and y in lanes. #}
{% set tiles = (in0_d3 + 127) // 128 %}
{% set fast = k == 2 and padding == 0 and stride == 2 %}
{% set short = fast and out0_d2 <= 32 %}
{% macro tap(first=false) -%}
    MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR6 {{ cr.one }}.L
{%- endmacro %}
{% macro gather(first) %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR9 LR12 ;;
    {% if tiles == 2 %}LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 1 ;;{% endif %}
    {{ tap(first) }} ;;
    {% for j in range(k - 1) %}
    INC LR9 1 ;;
    BGE.S LR9 LR10 gather_end_{{ first }} ;;
    {{ tap() }} ;;
    {% endfor %}
gather_end_{{ first }}:
    INC LR11 1 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR4 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    SET LR2 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
    {% if fast %}
    SET LR11 LR1 ; SET LR12 LR5 ;;
    {% if tiles == 2 %}
    BLT.S LR5 {{ cr.lane128 }} column_ready ;;
    INC LR11 1 ; DEC LR12 128 ;;
column_ready:
    {% endif %}
    DEC LR11 {{ tiles }} ; DEC LR12 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ; SET LR9 LR12 ;;
    {% else %}
    SET LR12 LR5 ; SET LR10 LR5 ;;
    INC LR10 {{ k }} ;;
    BGE.S LR12 LR0 x_start_ok ;;
    SET LR12 CR0 ;;
x_start_ok:
    BGE.S {{ cr.width }} LR10 pixel ;;
    SET LR10 {{ cr.width }} ;;
    {% endif %}
pixel:
    {% if short %}
    {# Read ahead into the other Ra bank; the final pair does not read ahead. #}
    {% for y in range(out0_d2) %}
    {{ tap(true) }} ; INC LR9 1 {% if not loop.first %}; LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }}{% endif %} ;;
    {{ tap() }} ; INC LR9 1 ;;
    {{ tap() }} ; INC LR9 127 {% if not loop.last %}; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }}{% endif %} ;;
    {{ tap() }} ; INC LR9 1 ;;
    {% if not loop.last %}SET LR9 LR12 ; INC LR6 1 ;;{% endif %}
    {% endfor %}
    {% elif fast %}
    {{ tap(true) }} ; INC LR9 1 ;;
    {{ tap() }} ; INC LR9 1 ;;
    {{ tap() }} ; INC LR9 127 ;;
    {{ tap() }} ; INC LR9 1 ; INC LR13 1 ;;
    {% else %}
    SET LR7 LR2 ; SET LR8 LR2 ;;
    INC LR8 {{ k }} ;;
    BGE.S LR7 LR0 y_start_ok ;;
    SET LR7 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR8 y_end_ok ;;
    SET LR8 {{ cr.height }} ;;
y_end_ok:
    ADD LR11 LR1 LR7 ;;
    {% if tiles == 2 %}ADD LR11 LR11 LR7 ;;{% endif %}
    {{ gather(true) }}
    BGE.S LR7 LR8 pixel_done ;;
tap_row:
    {{ gather(false) }}
    BLT.S LR7 LR8 tap_row ;;
pixel_done:
    INC LR2 {{ stride }} ; INC LR13 1 ;;
    {% endif %}
    {% if not short %}
    BGE.S LR13 {{ cr.outheight }} save_tail ;;
    INC LR6 1 ;;
    {% if out0_d2 > 128 %}
    BLT.S LR6 {{ cr.lane128 }} next_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR6 CR0 ;;
next_pixel:
    {% endif %}
    {% if fast %}
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 {{ tiles }} ; SET LR9 LR12 ; BEQ LR0 LR0 pixel ;;
    {% else %}
    BEQ LR0 LR0 pixel ;;
    {% endif %}
    {% endif %}
save_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR4 1 ; INC LR5 {{ stride }} ;;
    BLT.S LR4 {{ cr.outwidth }} column ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.rows }} channel ;;
    HALT ;;
