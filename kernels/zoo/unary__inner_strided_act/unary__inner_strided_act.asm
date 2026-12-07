{% macro transpose_chunk(tag, channels, ds_half, optimized=True) %}
{% if tag == 'directlast' %}
    SET LR7 LR6 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    ADDB LRD2 LR11 ; SET LR10 LR12 ; SET LR15 LR6 ;;
{% set span = (channels - 2) * (in0_d2 // 128) %}
{% for start in range(0, span, 255) %}
    INC LR15 {{ [span - start, 255] | min }} ;;
{% endfor %}
{% for p in range(8) %}
    SET LR5 CR0 ; SET LR6 LR7 ; LD.MULT R0 LR6 {{ cr.in0 }}
    {%- if p > 0 %} ; ADDBI LRD2 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR6 LR6 LR14 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
direct_{{ tag }}_{{ p }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD4 1 ; ADD LR6 LR6 LR14 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR6 LR15 direct_{{ tag }}_{{ p }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD4 1 ; ADD LR6 LR6 LR14{% if p == 7 %} ; SET LR12 LR10{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.{{ ds_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% if p < 7 %}
    INC LR10 {{ (out0_d2 + 127) // 128 }} ;;
{% endif %}
{% endfor %}
{% else %}
{% set groups = channels // 8 %}
    SET LR7 CR0 ; SET LR15 CR0 ; SET LR2 {{ cr.linear_lo }} ;;
    DEC LR7 1 ; INC LR15 {{ groups - (3 if groups >= 3 else 2) }} ; SET LR3 {{ cr.linear_hi }} ;;
    ADDB LRD2 LR11 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
stage_{{ tag }}:
{% for c in range(8) %}
    MULT.VE LR0 {{ cr.tile_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; ADD LR6 LR6 LR14
    {%- if c == 0 %} ; SET LR4 {{ cr.stride_lo }} ; SET LR5 {{ cr.stride_hi }}{% else %} ; ADDBI LRD4 1{% endif %}
    {%- if c == 7 %} ; INC LR7 1 ; ACTIVATE.QUANTIZE relu {{ cr.active }}.H {{ cr.tile_format }}.H {{ cr.tiles }} LR7 ; BLT.S LR7 LR15 stage_{{ tag }}{% endif %}
    {%- if c < 7 or groups >= 3 %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% if groups >= 3 %}
{% for c in range(8) %}
    MULT.VE LR0 {{ cr.tile_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; ADD LR6 LR6 LR14
    {%- if c == 0 %} ; SET LR4 {{ cr.stride_lo }} ; SET LR5 {{ cr.stride_hi }}{% else %} ; ADDBI LRD4 1{% endif %}
    {%- if c == 7 %} ; INC LR7 1 ; ACTIVATE.QUANTIZE relu {{ cr.active }}.H {{ cr.tile_format }}.H {{ cr.tiles }} LR7{% else %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endif %}
    SET LR10 LR12 ; SET LR7 CR0 ; SET LR2 {{ cr.linear_lo }} ; LD.MULT R0 LR7 {{ cr.tiles }} ;;
    SET LR3 {{ cr.linear_hi }} ;;
{% for p in range(8) %}
{% for g in range(groups) %}
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.tile_format }}.H ; ACC.RESHAPE LRD2 LRD4 0
    {%- if g == 0 %} ; SET LR4 {{ cr.linear_lo }} ; SET LR5 {{ cr.linear_hi }}{% if optimized and p > 0 and groups > 1 %} ; ADDBI LRD2 8{% endif %}{% else %} ; ADDBI LRD4 8{% if optimized and g == 1 and p > 0 %} ; INC LR10 {{ (out0_d2 + 127) // 128 }}{% endif %}{% endif %}
    {%- if tag == 'full' and p == 7 and g == groups - 3 %} ; SET LR15 CR0{% endif %}
    {%- if tag == 'full' and p == 7 and g == groups - 2 %} ; INC LR15 {{ (out0_d2 - 1) // 128 }}{% endif %}
    {%- if tag == 'full' and p == 7 and g == groups - 1 %} ; INC LR12 1 ; INC LR8 1{% endif %}
    {%- if tag == 'last' and p == 7 and g == groups - 1 %} ; SET LR12 LR10{% endif %}
    {%- if g == groups - 1 %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.{{ ds_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10{% endif %}
    {%- if g < groups - 1 %} {% if not optimized or g != 0 or p == 0 %}; INC LR7 1 {% endif %}; LD.MULT R0 LR7 {{ cr.tiles }}{% elif optimized and p < 7 and groups > 1 %} ; SET LR7 CR1 ; LD.MULT R0 LR0 {{ cr.tiles }}{% endif %} ;;
{% endfor %}
{% if p < 7 and (groups == 1 or not optimized) %}
    SET LR7 CR0 ; ADDBI LRD2 8 ; INC LR10 {{ (out0_d2 + 127) // 128 }} ; LD.MULT R0 LR7 {{ cr.tiles }} ;;
{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ;;
tile:
    SET LR6 LR1 ; SET LR8 CR0 ;;
{% if out0_d2 > 128 %}
full_chunk:
    {{ transpose_chunk('full', 128, 'L') }}
    BLT.S LR8 LR15 full_chunk ;;
{% endif %}
{% if out0_d2 > 256 %}
    BEQ {{ cr.qf_in0 }}.L {{ cr.qf_out0 }}.L direct_last ;;
    {{ transpose_chunk('last', (out0_d2 - 1) % 128 + 1, 'H') }}
    B last_done ;;
direct_last:
    {{ transpose_chunk('directlast', (out0_d2 - 1) % 128 + 1, 'H') }}
last_done:
{% else %}
    {{ transpose_chunk('last', (out0_d2 - 1) % 128 + 1, 'H') }}
{% endif %}
    INC LR11 8 ; INC LR12 {{ (out0_d2 + 127) // 128 }} ;;
    SUB LR12 LR12 LR8 ;;
    BGE.S LR12 LR9 done ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR11 LR15 tile ;;
    SET LR11 CR0 ; INC LR1 1 ; INC LR13 1 ;;
    BLT.S LR13 LR14 tile ;;
    SET LR13 CR0 ; ADD LR1 LR1 {{ cr.tile_format }}.L ; BEQ LR0 CR0 tile ;;
done:
    HALT ;;
