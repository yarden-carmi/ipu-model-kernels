{% set qi = cr.qf_in0 ~ '.L' %}
{% set activation = act_out0 | default('identity') %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set pipeline = kh * kw <= 9 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if kh == 3 and kw == 3 and ib == 1 and stride == 1 and padding == 1 and 3 <= out0_d2 <= 64 and out0_d2 == in0_d2 and out0_d3 == in0_d3 and out0_d3 >= 4 and out0_d3 % 2 == 0 %}
{# A packed output row fits two complete columns. Dispatch on x once per
   column and peel the top and bottom pixels, so no tap needs a bounds test.
   Advance the AGG slot in the pixel prologue, after the preceding sum. #}
{% macro column_pixel(ylo, yhi, xlo, xhi, repeat='') %}
    SET LR9 LR4 ; SET LR5 LR14 ; INC LR8 1 ;;
    {% if ylo or xlo %}INC LR9 {{ ylo * in0_d3 + xlo }} ;{% endif %} LD.MULT R0 LR9 {{ cr.in0 }} ;;
    INC LR5 {{ 2 + 2 * (3 * ylo + xlo) }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% for y in range(ylo, yhi) %}
{% for x in range(xlo, xhi) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% if y + 1 == yhi and x + 1 == xhi %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR2 1 ; ADD LR4 LR4 {{ cr.input_steps }}.L {{ '; BLT.S LR2 LR11 ' ~ repeat if repeat else '' }} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR9 {{ 1 if x + 1 < xhi else in0_d3 + xlo - x }} ; INC LR5 {{ 1 if x + 1 < xhi else 2 * (3 + xlo - x) - 1 }} ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR11 CR0 ; SET LR10 {{ cr.input_hw }}.L ;;
    INC LR11 {{ out0_d2 - 2 }} ; DEC LR10 1 ;;
fast_channel:
    SET LR12 CR0 ; SET LR3 CR0 ;;
    DEC LR12 {{ in0_d3 + 1 }} ;;
fast_pair:
    SET LR15 LR3 ; SET LR8 CR0 ; SET LR5 LR14 ; LD.MULT.CYCLIC LR14 {{ cr.weights }} LR0 ;;
    INC LR15 2 ; INC LR5 1 ; DEC LR8 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
fast_column:
    SET LR4 LR12 ; SET LR2 CR0 ; BEQ LR3 CR0 left_column ;;
    BEQ LR3 LR10 right_column ;;
{% for tag, xlo, xhi in [('middle', 0, 3), ('left', 1, 3), ('right', 0, 2)] %}
{{ tag }}_column:
    {{ column_pixel(1, 3, xlo, xhi) }}
{{ tag }}_rows:
    {{ column_pixel(0, 3, xlo, xhi, tag ~ '_rows') }}
    {{ column_pixel(0, 2, xlo, xhi) }}
    {% if tag != 'right' %}B column_done ;;{% endif %}
{% endfor %}
column_done:
    INC LR12 1 ; INC LR3 1 ;;
    BLT.S LR3 LR15 fast_column ;;
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR3 {{ cr.input_hw }}.L fast_pair ;;
    ADD LR14 LR14 {{ cr.filter_step }} ;;
    BLT.S LR14 {{ cr.filter_end }} fast_channel ;;
    HALT ;;
{% else %}
{% macro dot_pair(advance) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR5 1 {{ advance }} ;;
{% endmacro %}
{% macro edge_tap(y, x) %}
    BLT.S LR7 CR0 skip_x_{{y}}_{{x}} ;;
    BGE.S LR7 {{ cr.input_hw }}.L skip_x_{{y}}_{{x}} ;;
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ dot_pair('; INC LR9 1') }}
{% endfor %}
    B next_x_{{y}}_{{x}} ;;
skip_x_{{y}}_{{x}}:
    INC LR5 {{ 2 * ib }} ; INC LR9 {{ ib }} ;;
next_x_{{y}}_{{x}}:
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
channel:
    SET LR12 CR0 ; SET LR3 CR0 ;;
    {{ offset('LR12', -padding * (in0_d3 + 1) * ib) }}
    {{ offset('LR3', -padding) }}
pair:
    SET LR4 LR12 ; SET LR2 CR0 ; SET LR15 LR3 ;;
    INC LR15 {{ 2 * stride }} ;;
    {{ offset('LR2', -padding) }}
{% if pipeline %}
    SET LR11 {{ cr.input_steps }}.L ;;
    {{ offset('LR11', 1 - kw * ib) }}
{% endif %}
row:
    SET LR8 CR0 ; SET LR5 LR14 ; LD.MULT.CYCLIC LR14 {{ cr.weights }} LR0 ;;
    INC LR5 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
pixel:
{% if pipeline %}
    {# All taps valid: stream the two weight digits and the next input panel. #}
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR5 LR14 ;;
    {% if kh > 1 %}INC LR6 {{ kh - 1 }} ;{% endif %}
    {% if kw > 1 %}INC LR7 {{ kw - 1 }} ;{% endif %}
    INC LR5 2 ; BLT.S LR2 CR0 edge ;;
    BLT.S LR3 CR0 edge ;;
    BGE.S LR6 {{ cr.input_hw }}.H edge ;;
    BGE.S LR7 {{ cr.input_hw }}.L edge ;;
    SET LR9 LR4 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% for y in range(kh) %}
    {% for x in range(kw) %}
    {% for c in range(ib) %}
        {% if y == kh - 1 and x == kw - 1 and c == ib - 1 %}
            {{ dot_pair('') }}
        {% else %}
            {% set step = 'ADD LR9 LR9 LR11' if x == kw - 1 and c == ib - 1 else 'INC LR9 1' %}
            {{ dot_pair('; ' ~ step ~ ' ; LD.MULT R0 LR9 ' ~ cr.in0) }}
            LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
        {% endif %}
    {% endfor %}
    {% endfor %}
    {% endfor %}
    B advance_pixel ;;
edge:
{% endif %}
    SET LR5 LR14 ; SET LR6 LR2 ; SET LR10 LR4 ;;
{% if pipeline %}
    INC LR5 2 ;;
{% for y in range(kh) %}
    BLT.S LR6 CR0 skip_y_{{y}} ;;
    BGE.S LR6 {{ cr.input_hw }}.H skip_y_{{y}} ;;
    SET LR7 LR3 ; SET LR9 LR10 ;;
{% for x in range(kw) %}
    {{ edge_tap(y, x) }}
{% endfor %}
    B next_y_{{y}} ;;
skip_y_{{y}}:
    INC LR5 {{ 2 * ib * kw }} ;;
next_y_{{y}}:
    INC LR6 1 ; ADD LR10 LR10 {{ cr.input_steps }}.L ;;
{% endfor %}
{% else %}
    INC LR5 2 ; SET LR11 CR0 ;;
ky:
    BLT.S LR6 CR0 skip_y ;;
    BGE.S LR6 {{ cr.input_hw }}.H skip_y ;;
    SET LR7 LR3 ; SET LR9 LR10 ; SET LR13 CR0 ;;
kx:
    BLT.S LR7 CR0 skip_x ;;
    BGE.S LR7 {{ cr.input_hw }}.L skip_x ;;
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {{ dot_pair('; INC LR9 1') }}
{% endfor %}
    B next_x ;;
skip_x:
    INC LR5 {{ 2 * ib }} ; INC LR9 {{ ib }} ;;
next_x:
    INC LR7 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.kernel_hw }}.L kx ;;
    B next_y ;;
skip_y:
    INC LR5 {{ 2 * ib * kw }} ;;
next_y:
    INC LR6 1 ; INC LR11 1 ; ADD LR10 LR10 {{ cr.input_steps }}.L ;;
    BLT.S LR11 {{ cr.kernel_hw }}.H ky ;;
{% endif %}
{% if pipeline %}
    SET LR11 {{ cr.input_steps }}.L ;;
    {{ offset('LR11', 1 - kw * ib) }}
advance_pixel:
{% endif %}
    INC LR2 {{ stride }} ; INC LR8 1 ; ADD LR4 LR4 {{ cr.input_steps }}.H ;;
    BLT.S LR2 {{ cr.output_ends }}.H continue_row ;;
    INC LR3 {{ stride }} ; SET LR2 CR0 ; INC LR12 {{ stride * ib }} ;;
    {{ offset('LR2', -padding) }}
    SET LR4 LR12 ; BGE.S LR3 {{ cr.output_ends }}.L last_pair ;;
    BGE.S LR3 LR15 pair_done ;;
continue_row:
    BLT.S LR8 {{ cr.row_end }} pixel ;;
    ACTIVATE.QUANTIZE {{ activation }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B row ;;
pair_done:
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.store_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B pair ;;
last_pair:
    ACTIVATE.QUANTIZE {{ activation }} {{ cr.store_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% if out0_d3 % 2 %}
    {% for p in range((2 * out0_d2 + 127) // 128 - (out0_d2 + 127) // 128) %}
    MULT.EE CR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% endfor %}
{% endif %}
    ADD LR14 LR14 {{ cr.filter_step }} ;;
    BLT.S LR14 {{ cr.filter_end }} channel ;;
    HALT ;;
{% endif %}
