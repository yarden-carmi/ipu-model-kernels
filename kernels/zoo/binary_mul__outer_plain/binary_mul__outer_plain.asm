{% set blocks = (in0_d1 + 127) // 128 %}
{% set pack = [in0_d2, 128 // in0_d3] | min %}
{% set plane = (in0_d2 + pack - 1) // pack %}
{% set width = pack * in0_d3 %}
{% set tail = (in0_d2 - (plane - 1) * pack) * in0_d3 %}
{% macro advance(op, reg, count) %}
{% for i in range((count + 126) // 127) %}
    {{ op }} {{ reg }} {{ [127, count - 127 * i] | min }} ;;
{% endfor %}
{% endmacro %}

{# Eight consecutive pixels become eight contiguous values per channel. #}
{% macro stage(n, repeat, label) %}
{% if repeat %}{{ label }}:
{% endif %}
    SET LR2 {{ cr.step_low }} ; SET LR3 {{ cr.step_high }} ; INC LR7 {{ blocks }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR6 ;;
{% for i in range(8) %}
    MULT.RC.VE LR6 {{ 'CR1' if i < n else 'CR0' }} 0 LR6 {{ cr.tile_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0
    {%- if i %} ; ADDBI LRD2 1{% endif %}
    {%- if i + 1 < n %} ; INC LR7 {{ blocks }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR6{% endif %}
    {%- if i == 7 %} ; ACTIVATE.QUANTIZE identity {{ cr.tile_ds }}.L {{ cr.qf_in0 }}.L {{ cr.tile }} LR8 ; INC LR8 1
    {%- if repeat %} ; DEC LR11 1 ; BLT.S CR1 LR11 {{ label }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro packed(n, ds, label) %}
{{ label }}:
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR9 LR10 ;;
    DEC LR8 1 ; INC LR11 {{ n // 8 }} ; DEC LR9 {{ plane }} ;;
{% if n >= 8 %}{{ stage(8, n >= 16, label ~ '_stage') }}{% endif %}
{% if n % 8 %}{{ stage(n % 8, false, '') }}{% endif %}
    SET LR4 {{ cr.seq_low }} ; SET LR5 {{ cr.seq_high }} ; SET LR14 CR0 ;;
    INC LR14 8 ;;
{{ label }}_channel:
    SUB LR8 LR6 CR1 ; SET LR2 {{ cr.seq_low }} ; SET LR3 {{ cr.seq_high }} ;;
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tile }} LR6 ;;
{% for i in range((n + 7) // 8) %}
    MULT.RC.VE LR6 LR12 0 LR6 {{ cr.tile_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD2 0
    {%- if i %} ; ADDBI LRD2 8{% endif %}
    {%- if i + 1 < (n + 7) // 8 %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tile }} LR6
    {%- else %} ; INC LR9 {{ plane }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9{% endif %} ;;
{% endfor %}
    INC LR12 1 ; DEC LR14 1 ; ADDBI LRD4 8 ; BLT.S CR1 LR14 {{ label }}_channel ;;
    DEC LR12 8 ;;
    INC LR10 1 ; DEC LR15 1 ;;
{% endmacro %}

    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    DEC LR7 {{ blocks }} ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
{{ advance('INC', 'LR13', in0_d1) }}
group:
    SET LR0 {{ cr.seq_low }} ; SET LR1 {{ cr.seq_high }} ; INC LR15 {{ plane }} ;;
    ADDB LRD0 LR12 ;;
{% if tail != width %}
    BEQ LR15 CR1 packed_tail ;;
{% endif %}
{{ packed(width, cr.full, 'packed_full') }}
{% if tail != width %}
    BLT.S CR1 LR15 packed_full ;;
{{ packed(tail, cr.tail, 'packed_tail') }}
{% else %}
    BNE LR15 CR0 packed_full ;;
{% endif %}
    INC LR9 1 ; DEC LR13 8 ;;
    SET LR10 LR9 ;;
    BEQ LR13 CR0 done ;;
{{ advance('DEC', 'LR7', in0_d2 * in0_d3 * blocks) }}
    INC LR12 8 ;;
    INC.MODP2 LR12 CR0 7 ;;
    BNE LR12 CR0 group ;;
    INC LR7 1 ;;
    {# The next channel block's scale row tracks the activation block. #}
    SET LR11 LR7 ;;
    INC LR11 {{ blocks }} ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    B group ;;
done:
    HALT ;;
