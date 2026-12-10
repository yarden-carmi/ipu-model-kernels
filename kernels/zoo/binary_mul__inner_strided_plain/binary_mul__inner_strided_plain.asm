{% set width = out0_d3 %}
{% set pack = [1, 128 // width] | max %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro lut(base) %}
    SET LR0 CR0 ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
{% macro product(coefficient, acc) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}

{# Preserve the runtime 1/sqrt(head width) coefficient from the source kernel. #}
    {{ lut(cr.lut_exp2) }}
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; SET LR4 CR1 ;;
    {{ product('CR1', 'ADD.FIRST') }}
    {% if width > 1 %}
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR4 1 ;;
    BLT.S LR4 LR15 scale_loop ;;
    {% endif %}
    {{ lut(cr.lut_rsqrt) }}
    ACTIVATE.QUANTIZE rsqrt {{ full }} {{ qi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; SET LR3 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ; DEC LR3 1 ;;

{# One input slice, at LR2:LR4. Two aligned cyclic windows suffice even when
   the slice straddles physical rows. Each product writes its final lanes. #}
{% macro slice(n, label, packed) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR6 LR4 ; SET LR8 {{ cr.index_lo }} ; SET LR9 {{ cr.index_hi }} ;;
    INC LR6 {{ n }} ;;
    BLE.S LR6 LR14 loaded_{{ label }} ;;
    SET LR6 LR2 ;;
    INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR14 ;;
loaded_{{ label }}:
    {% if width > 64 %}
    SET LR13 LR4 ;;
    INC.MODP2 LR13 CR0 4 ;;
    SUB LR5 LR4 LR13 ;;
    {% endif %}
    {% for h in range((n + 63) // 64) %}
    {% set count = [64, n - h * 64] | min %}
    SET LR6 {{ cr.index_lo }} ; SET LR7 {{ cr.index_hi }} {% if h %}; SET LR8 {{ cr.index_lo }}{% endif %} ;;
    {% if h %}SET LR9 {{ cr.index_hi }} ; INC LR5 64 ;;{% endif %}
    {% if count < 8 %}
    ADDBI LRD6 {{ count - 8 }} ; ADDBI LRD8 {{ count - 8 }} ;;
    {% endif %}
    ADDB LRD6 LR13 {% if packed %}; ADDB LRD8 LR15{% endif %}{% if h %}; ADDBI LRD8 64{% endif %} ;;
    {% for j in range((count + 7) // 8) %}
    {% set start = [8*j, count-8] | min %}
    {% set step = start - 8*(j-1) %}
    MULT.RC.VE LR5 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 {{ [0, 8-count] | max }}
    {% if j %}; ADDBI LRD6 {{ step }} ; ADDBI LRD8 {{ step }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

batch:
    SET LR1 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
head:
    ADD LR2 LR10 LR1 ; SET LR12 CR0 ; SET LR15 CR0 ;;
    {% if width <= 64 %}
    SET LR13 LR4 ;;
    INC.MODP2 LR13 CR0 4 ;;
    SUB LR5 LR4 LR13 ;;
    {% endif %}
token:
    {% if width <= 128 %}
    {{ slice(width, 'packed', true) }}
    INC LR2 {{ chunks }} ; INC LR12 1 ; INC LR15 {{ width }} ;;
    BEQ LR12 {{ cr.out0_d2 }} end_head ;;
    {% if pack > 1 %}
    BLT.S LR15 {{ cr.ds_tail }}.H token ;;
    {% endif %}
    {{ store(cr.ds_pair ~ '.L') }}
    SET LR15 CR0 ; B token ;;
end_head:
    {{ store(cr.ds_tail ~ '.L') }}
    {% else %}
    SET LR15 CR0 ;;
    INC LR15 {{ width // 128 }} ;;
wide_chunk:
    {{ slice(128, 'wide', false) }}
    {{ store(full) }}
    INC LR2 1 ; DEC LR15 1 ;;
    BGT.S LR15 CR0 wide_chunk ;;
    {% if width % 128 %}
    {{ slice(width % 128, 'tail', false) }}
    {{ store(cr.ds_tail ~ '.L') }}
    {% endif %}
    INC LR2 {{ chunks - width // 128 }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d2 }} token ;;
    {% endif %}
    INC LR11 1 ;;
    BEQ LR11 {{ cr.out0_d1 }} end_batch ;;
    {% if width // 128 %}INC LR1 {{ width // 128 }} ;;
    {% endif %}
    {% if width % 128 %}
    INC LR4 {{ width % 128 }} ;;
    BLT.S LR4 LR14 head ;;
    DEC LR4 128 ; INC LR1 1 ;;
    {% endif %}
    B head ;;
end_batch:
    SUB LR10 LR2 LR1 ;;
    BLT.S LR10 {{ cr.input_rows }} batch ;;
    HALT ;;
