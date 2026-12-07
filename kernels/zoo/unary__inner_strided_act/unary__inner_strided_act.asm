{% macro transpose_chunk(tag, channels, ds_half, direct=0) %}
{# Stage the leading channels as 8x8 blocks. If direct is nonzero,
   fill the remaining accumulator lanes from input before the final store. #}
{% set groups = (channels - direct) // 8 %}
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
{% if direct %}
    SET LR15 LR6 ;;
{% set span = (direct - 2) * (in0_d2 // 128) %}
{% for start in range(0, span, 255) %}
    INC LR15 {{ [span - start, 255] | min }} ;;
{% endfor %}
{% endif %}
{% for p in range(8) %}
{% for g in range(groups) %}
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.tile_format }}.H ; ACC.RESHAPE LRD2 LRD4 0
    {%- if g == 0 %} ; SET LR4 {{ cr.linear_lo }} ; SET LR5 {{ cr.linear_hi }}{% if not direct and p > 0 and groups > 1 %} ; ADDBI LRD2 8{% endif %}{% else %} ; ADDBI LRD4 8{% if not direct and g == 1 and p > 0 %} ; INC LR10 {{ (out0_d2 + 127) // 128 }}{% endif %}{% endif %}
    {%- if g == groups - 1 and not direct %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.{{ ds_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10{% endif %}
    {%- if g < groups - 1 %} {% if direct or g != 0 or p == 0 %}; INC LR7 1 {% endif %}; LD.MULT R0 LR7 {{ cr.tiles }}{% elif direct %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% elif p < 7 and groups > 1 %} ; SET LR7 CR1 ; LD.MULT R0 LR0 {{ cr.tiles }}{% endif %} ;;
{% endfor %}
{% if direct %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR7 LR6 ;;
    ADDB LRD2 LR11 ; ADDBI LRD4 1 ;;
    {%- if p > 0 %}
    ADDBI LRD2 {{ p }} ;;
    {%- endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR7 LR7 LR14 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
direct_{{ tag }}_{{ p }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD4 1 ; ADD LR7 LR7 LR14 ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR7 LR15 direct_{{ tag }}_{{ p }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD4 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.{{ ds_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% if p < 7 %}
    SET LR7 CR0 ; SET LR2 {{ cr.linear_lo }} ; SET LR3 {{ cr.linear_hi }} ; LD.MULT R0 LR7 {{ cr.tiles }} ;;
    ADDBI LRD2 {{ (p + 1) * 8 }} ; INC LR10 {{ (out0_d2 + 127) // 128 }} ;;
{% endif %}
{% elif p < 7 and groups == 1 %}
    SET LR7 CR0 ; ADDBI LRD2 8 ; INC LR10 {{ (out0_d2 + 127) // 128 }} ; LD.MULT R0 LR7 {{ cr.tiles }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ;;
tile:
    SET LR6 LR1 ; SET LR8 CR0 ;;
{% if out0_d2 > 128 %}
full_chunk:
    {{ transpose_chunk('full', 128, 'L') }}
    SET LR15 CR0 ; INC LR12 1 ; INC LR8 1 ;;
    INC LR15 {{ (out0_d2 - 1) // 128 }} ;;
    BLT.S LR8 LR15 full_chunk ;;
{% endif %}
{% if out0_d2 > 256 %}
    {# For equal QFs, bypass scratch for half the tail chunk to limit
       intermediate rounding while still reusing the staged half. #}
    BNE {{ cr.qf_in0 }}.L {{ cr.qf_out0 }}.L staged_last ;;
    {% set tail = (out0_d2 - 1) % 128 + 1 %}
    {{ transpose_chunk('hybrid', tail, 'H', tail // 32 * 8) }}
    B last_done ;;
staged_last:
{% endif %}
    {{ transpose_chunk('last', (out0_d2 - 1) % 128 + 1, 'H') }}
{% if out0_d2 > 256 %}
last_done:
{% endif %}
    SET LR12 LR10 ; INC LR11 8 ;;
    INC LR12 {{ (out0_d2 + 127) // 128 }} ;;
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
