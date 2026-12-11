{% set pitch = (in0_d3 + 127) // 128 %}
{% set blocks = (out0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set dot = stride == 2 or kw - padding > 4 %}
{% set phases = 16 // stride %}
{% macro offset(reg, delta) %}
{% for n in range(0, delta | abs, 255) %}
    {{ 'INC' if delta > 0 else 'DEC' }} {{ reg }} {{ [255, (delta | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

{# Consume all horizontal scalars before replacing the cyclic row. #}
{% macro horizontal(b, straight) %}
    {% if b < pitch %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR11
        {% if straight and b + 1 < pitch %}; SET LR13 LR8 ; ADD LR12 LR11 LR11{% endif %} ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ;;
    {% endif %}
    {% if padding and b > 0 and b <= pitch %}
    SET LR13 LR8 ;;
    DEC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
    {% endif %}
    {% if kw - 1 > padding and b + 1 < pitch %}
    {% if not straight %}SET LR13 LR8 ; ADD LR12 LR11 LR11 ;;{% endif %}
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR12 ;;
    {% elif kw - 1 > padding and b >= pitch %}
    ADD LR12 LR11 LR11 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR12 ;;
    {% endif %}
    LD.MULT R0 LR9 {{ cr.weights }} ; SET LR10 CR0 ; SET LR12 LR11 ; SET LR15 CR0 ;;
    {% if padding %} DEC LR12 {{ padding }} ;; {% endif %}
    {% set state = namespace(mask=0) %}
    {% for x in range(kw) %}
    {% set dx = x - padding %}
    {% set mask = -dx if (dx < 0 and b == 0) or (dx > 0 and b + 1 == pitch) else 0 %}
    MULT.RC.VE LR12 LR10 0 LR15 {{ full }} {{ q }} ; ACC.ADD
        {% if x %}; INC LR10 1 ; INC LR12 1{% endif %}
         {% if mask != state.mask %}; {{ 'INC' if mask > state.mask else 'DEC' }} LR15 {{ (mask - state.mask) | abs }}{% endif %} ;;
    {% set state.mask = mask %}
    {% endfor %}
{% endmacro %}

{% macro vector(b) %}
    {% set straight = padding == 0 and pitch == 2 and kh == 3 and kw == 3 %}
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR6 LR4 ; SET LR9 LR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 1 ;;
channels_{{ b }}:
    {% if not straight %}SET LR7 LR2 ;{% endif %} ADD LR8 LR6 LR2 ;;
    {% for i in range(pitch - 1) %} ADD LR8 LR8 LR2 ;; {% endfor %}
    {{ offset('LR8', b - padding * pitch) }}
    {% if straight %}
    {# Pre-padded tiles have three valid rows at every output position. #}
    {% for y in range(kh) %}
    {{ horizontal(b, true) }}
    INC LR9 1 ; INC LR8 {{ pitch }} ;;
    {% endfor %}
    {% else %}
    {{ offset('LR7', -padding) }}
vertical_{{ b }}:
    {% if padding %}
    BLT.S LR7 CR0 skip_{{ b }} ;;
    BGE.S LR7 {{ cr.heights }}.L skip_{{ b }} ;;
    {% endif %}
    {{ horizontal(b, false) }}
skip_{{ b }}:
    INC LR9 1 ; INC LR7 1 ; INC LR8 {{ pitch }} ;;
    SET LR13 LR2 ;;
    {{ offset('LR13', kh - padding) }}
    BLT.S LR7 LR13 vertical_{{ b }} ;;
    {% endif %}
    ADD LR6 LR6 {{ cr.plane }} ;;
    BLT.S LR6 LR5 channels_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b + 1 == blocks else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}

{# For stride or taps outside the cyclic shift range, each real multiply
   computes a short horizontal dot and adds it directly to its output lane. #}
{% macro segment(s, first, stop) %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    INC LR12 125 ;;
    {{ offset('LR11', first) }}
pixel_{{ s }}:
    SET LR6 LR4 ; ADD LR9 LR1 LR15 ;;
    INC LR9 1 ;;
dot_channel_{{ s }}:
    SET LR7 LR2 ; ADD LR8 LR6 LR2 ;;
    {% for i in range(pitch - 1) %} ADD LR8 LR8 LR2 ;; {% endfor %}
    {{ offset('LR7', -padding) }}
    {{ offset('LR8', s - padding * pitch) }}
dot_vertical_{{ s }}:
    BLT.S LR7 CR0 dot_skip_{{ s }} ;;
    BGE.S LR7 {{ cr.heights }}.L dot_skip_{{ s }} ;;
    {% for d in [-1, 0, 1] %}
    SET LR10 CR0 ; SET LR13 LR8 ;;
    {{ offset('LR10', 128 * (d + 1)) }}
    {% if 0 <= s+d < pitch %}
    {{ offset('LR13', d) }}
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ;;
    {% else %}
    LD.MULT.CYCLIC LR0 {{ cr.weights }} LR10 ;;
    {% endif %}
    {% endfor %}
    LD.MULT R0 LR9 {{ cr.weights }} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR11 {{ full }} ;;
dot_skip_{{ s }}:
    INC LR9 {{ phases }} ; INC LR7 1 ; INC LR8 {{ pitch }} ;;
    SET LR13 LR2 ;;
    {{ offset('LR13', kh - padding) }}
    BLT.S LR7 LR13 dot_vertical_{{ s }} ;;
    ADD LR6 LR6 {{ cr.plane }} ;;
    BLT.S LR6 LR5 dot_channel_{{ s }} ;;
    INC LR11 1 ; INC LR15 1 ; SET LR13 CR0 ;;
    INC LR13 {{ stop }} ;;
    BGE.S LR11 LR13 dot_end_{{ s }} ;;
    SET LR13 CR0 ;;
    INC LR13 {{ phases }} ;;
    BLT.S LR15 LR13 pixel_{{ s }} ;;
    INC LR12 16 ; SET LR15 CR0 ; B pixel_{{ s }} ;;
dot_end_{{ s }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ; INC LR1 1 ;;
group:
    ADD LR5 LR4 {{ cr.planes }} ;;
channel:
    SET LR2 CR0 ;;
rows:
    {% for b in range(blocks) %}
    {% if dot %}
    LD.MULT R0 LR1 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    {% for p in range(stride) %}
    {% set first = p * (128 // stride) %}
    {% set stop = [first + 128 // stride, out0_d3 - b * 128] | min %}
    {% if first < stop %}
    {{ segment(b * stride + p, first, stop) }}
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b + 1 == blocks else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    {% else %}
    {{ vector(b) }}
    {% endif %}
    {% endfor %}
    INC LR2 {{ stride }} ;;
    BLT.S LR2 {{ cr.heights }}.H rows ;;
    ADD LR1 LR1 {{ cr.weight_step }} ; INC LR14 1 ;;
    BGE.S LR1 {{ cr.weight_rows }} done ;;
    BLT.S LR14 {{ cr.limits }}.L channel ;;
    SET LR4 LR5 ; SET LR14 CR0 ; B group ;;
done:
    HALT ;;
