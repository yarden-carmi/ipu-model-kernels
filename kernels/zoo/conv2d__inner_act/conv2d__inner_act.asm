{% set pitch = (in0_d3 + 127) // 128 %}
{% set blocks = (out0_d3 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set shifts = ['LR10', 'LR0', 'LR11', 'LR12'] %}

{# One load ahead; the shifted taps share the resident scanline. #}
{% macro valid_taps(b, bank, drain=false, repeat=false) %}
{% for y in range(3) %}
{% for x in range(3) %}
    MULT.RC.VE {{ shifts[x + 1] }} LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    {%- if x == 0 and y == 0 %} ; SET LR15 {{ 'LR9' if bank else 'CR0' }}{% else %} ; INC LR15 1{% endif %}
    {%- if x == 0 and b + 1 < pitch %} ; ADD LR14 LR6 CR1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR9{% endif %}
    {%- if x == 1 and y == 2 and not drain %} ; INC LR7 1 ; LD.MULT R{{ 1 - bank }} LR7 {{ cr.weights }}{% endif %}
    {%- if x == 2 and y < 2 %} ; INC LR6 {{ pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %}
    {%- if x == 2 and y == 2 and not drain %} ; ADD LR6 LR6 {{ cr.plane_step }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR8 1{% if repeat %} ; BLT.S LR8 {{ cr.channel_end }} channel_{{ b }}{% endif %}{% endif %}
    ;;
{% endfor %}
{% endfor %}
{% endmacro %}

{% macro padded_taps(b) %}
channel_{{ b }}:
    SET LR15 LR10 ;;
{% for y in range(3) %}
{% if y in [0, 2] %}
    BEQ LR2 {{ 'CR0' if y == 0 else cr.output_height }} skip_{{ b }}_{{ y }} ;;
{% endif %}
{% if b %}
    DEC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% else %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endif %}
{% for x in range(3) %}
    MULT.RC.VE {{ shifts[x] }} LR15 0 {{ 'LR11' if not b and x == 0 else ('LR10' if x == 2 and (b + 1) * 128 == in0_d3 else 'LR0') }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR15 1
    {%- if x == 0 and b + 1 < pitch %} ; ADD LR14 LR6 CR1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR9{% endif %}
    {%- if x == 2 %} ; INC LR6 {{ pitch }}{% endif %} ;;
{% endfor %}
{% if y in [0, 2] %}
    B next_{{ b }}_{{ y }} ;;
skip_{{ b }}_{{ y }}:
    INC LR15 3 ; INC LR6 {{ pitch }} ;;
next_{{ b }}_{{ y }}:
{% endif %}
{% endfor %}
    ADD LR6 LR6 {{ cr.plane_step }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    DEC LR6 {{ 3 * pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_end }} channel_{{ b }} ;;
{% endmacro %}

{% macro block(b) %}
    SET LR6 LR4 ; SET LR7 LR1 ; SET LR8 CR0 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    INC LR7 1 {% if b %}; INC LR6 {{ b }}{% endif %} ; SET LR15 LR10 ;;
{% if padding %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    {{ padded_taps(b) }}
{% else %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
{% if cin % 2 == 0 %}
    {{ valid_taps(b, 0) }}
{% endif %}
{% if cin > 2 %}
channel_{{ b }}:
    {{ valid_taps(b, (cin + 1) % 2) }}
    {{ valid_taps(b, cin % 2, repeat=true) }}
{% endif %}
    {{ valid_taps(b, (cin + 1) % 2, drain=true) }}
{% endif %}
    INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == blocks - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR1 ;;
    SET LR12 CR1 ; SET LR13 CR0 ; DEC LR3 1 ;;
    SET LR5 CR0 ;;
    INC LR9 128 ; DEC LR10 1 ; INC LR12 1 ;;
{% if padding %}
    INC LR13 128 ;; INC LR13 128 ;; INC LR13 128 ;;
{% endif %}
output_channel:
    SET LR2 CR0 ; SET LR4 CR0 ;;
{% if padding %} DEC LR4 {{ pitch }} ;; {% endif %}
output_row:
{% for b in range(blocks) %}
    {{ block(b) }}
{% endfor %}
    INC LR4 {{ pitch }} ; INC LR2 1 ; BLT.S LR2 {{ cr.output_height }} output_row ;;
    ADD LR1 LR1 {{ cr.weight_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.output_end }} output_channel ;;
    HALT ;;
