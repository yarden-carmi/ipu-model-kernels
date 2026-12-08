{% set qi = cr.qf_in0 ~ '.L' %}
{% set activation = act_out0 | default('identity') %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set pipeline = kh * kw <= 9 %}
{% set short = kh == 3 and kw == 3 and padding == 1 and stride == 1 and ib == 1 and 3 <= in0_d2 and 3 <= in0_d3 <= 16 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{# Select the valid rectangle once per pixel. Each scheduled tap loads its
   residual weight during the high dot, and the next input during the low dot. #}
{% macro rectangle(ys, ye, xs, xe) %}
    SET LR9 LR4 ; SET LR5 LR14 ;;
    INC LR5 {{ 2 + 2 * (3 * ys + xs) }} ; {% if ys or xs %}INC LR9 {{ ys * in0_d3 + xs }} ;{% endif %} LD.MULT R0 LR9 {{ cr.in0 }} ;;
    {% for y in range(ys, ye) %}
    {% for x in range(xs, xe) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR8 {{ full }}
    {%- if x + 1 < xe or y + 1 < ye %}
        ; INC LR5 {{ 1 if x + 1 < xe else 2 * (3 + xs - x) - 1 }} ; INC LR9 {{ 1 if x + 1 < xe else in0_d3 + xs - x }} ; LD.MULT R0 LR9 {{ cr.in0 }}
    {%- endif %} ;;
    {% endfor %}
    {% endfor %}
    B advance_pixel ;;
{% endmacro %}
{% macro x_cases(tag, ys, ye) %}
    BLT.S LR3 CR0 left_{{ tag }} ;;
    BGE.S LR7 {{ cr.input_hw }}.L right_{{ tag }} ;;
    {{ rectangle(ys, ye, 0, 3) }}
left_{{ tag }}:
    {{ rectangle(ys, ye, 1, 3) }}
right_{{ tag }}:
    {{ rectangle(ys, ye, 0, 2) }}
{% endmacro %}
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
{% if pipeline and not short %}
    SET LR11 {{ cr.input_steps }}.L ;;
    {{ offset('LR11', 1 - kw * ib) }}
{% endif %}
row:
    SET LR8 CR0 ; SET LR5 LR14 ; LD.MULT.CYCLIC LR14 {{ cr.weights }} LR0 ;;
    INC LR5 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
pixel:
{% if short %}
    SET LR6 LR2 ; SET LR7 LR3 ; BLT.S LR2 CR0 top ;;
    INC LR6 2 ; INC LR7 2 ;;
    BGE.S LR6 {{ cr.input_hw }}.H bottom ;;
    {{ x_cases('middle', 0, 3) }}
top:
    INC LR7 2 ;;
    {{ x_cases('top', 1, 3) }}
bottom:
    {{ x_cases('bottom', 0, 2) }}
advance_pixel:
{% else %}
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
