{% set chunks = (k + 127) // 128 %}
{% set blocks = (m + 127) // 128 %}
{% set pad = ((out0_d2 + 63) // 64) * ((64 * out0_d3 + 127) // 128) - blocks %}
{% macro mac(index='LR0') %}
    MULT.RC.VE {{ index }} LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1
{%- endmacro %}
{% macro reduce(count, name) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.coeff }} ; DEC LR6 1 ; DEC LR7 1 ;;
{% if count > 1 %}
{% if m == 64 %}
    INC LR7 {{ count - 3 }} ;;
{{ name }}:
    {{ mac() }} ;;
    {{ mac('LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ; BLT.S LR6 LR7 {{ name }} ;;
    {{ mac() }} ;;
{% else %}
    INC LR7 {{ count - 2 }} ;;
{{ name }}:
    {{ mac() }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.blocks }} ; BLT.S LR6 LR7 {{ name }} ;;
{% endif %}
{% endif %}
    ADD LR4 LR4 {{ cr.blocks }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR9 CR0 ; SET LR1 CR0 ;;
    DEC LR9 1 ; SET LR14 {{ cr.n }} ;;
{% if m == 64 %}
    SET LR3 CR0 ;;
    INC LR3 64 ;;
{% endif %}
{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR1 ;;
{% endfor %}
{% macro copy(ds) %}
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endmacro %}
{% macro padding(name) %}
{% if pad > 0 %}
    SET LR13 CR0 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR13 {{ pad }} ;;
{{ name }}:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; DEC LR13 1 ; BNE LR13 CR1 {{ name }} ;;
{% endif %}
{% endmacro %}
copy_channel:
{% if blocks > 1 %}
    SET LR12 {{ cr.blocks }} ;;
    DEC LR12 1 ;;
copy_full:
    {{ copy(cr.full) }}
    DEC LR12 1 ; BNE LR12 CR1 copy_full ;;
{% endif %}
    {{ copy(cr.tail) }}
    {{ padding('copy_padding') }}
    DEC LR14 1 ; BNE LR14 CR1 copy_channel ;;
    SET LR10 CR0 ; SET LR5 {{ cr.n }} ;;
channel:
    SET LR11 CR0 ; SET LR12 {{ cr.blocks }} ;;
tile:
    SET LR2 LR10 ;;
{% for plane in range(2) %}
    SET LR4 LR11 ; SET LR8 {{ cr.groups }} {% if plane %}; INC LR2 1{% endif %} ;;
    LD.MULT R0 LR2 {{ cr.coeff }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if not plane %}.FIRST{% endif %} ;;
{% if chunks > 1 %}
full_chunk_{{ plane }}:
    {{ reduce(128, 'full_tap_' ~ plane) }}
    {{ mac('LR3' if m == 64 else 'LR0') }} ; DEC LR8 1 ; BNE LR8 CR1 full_chunk_{{ plane }} ;;
{% endif %}
    {{ reduce((k - 1) % 128 + 1, 'last_tap_' ~ plane) }}
    {{ mac('LR3' if m == 64 else 'LR0') }} {% if plane %}; DEC LR12 1 ; BEQ LR12 CR1 last_tile{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; INC LR11 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    {{ padding('gemm_padding') }}
    ADD LR10 LR2 CR1 ; DEC LR5 1 ; BNE LR5 CR1 channel ;;
    HALT ;;
