{# The view has flat offset a + b*d0 + c*d0*d1. Keep that offset
   split into quotient q and remainder z by the stored last dimension.
   Keep the remainder scaled by the packed layout's row stride.
   The packed layout puts z first, then groups of 64 y positions, then x. #}
{% macro advance(prefix, q, z, dq, dz) %}
{% if dq %}
    ADD {{ q }} {{ q }} {{ cr.column_q }} ;
{% endif %}
{% if dz %}
{% if dz == 'column' %}
    ADD {{ z }} {{ z }} {{ cr.column_z }} ;
{% else %}
    ADD {{ z }} {{ z }} {{ cr.row_step }} ;
{% endif %}
    NOP ;;
{{ prefix }}_wrap:
    BLT.S {{ z }} {{ cr.depth_span }} {{ prefix }}_ready ;;
    SUB {{ z }} {{ z }} {{ cr.depth_span }} ; INC {{ q }} 1 ;
{% if dz == 'column' or dz <= in0_d2 %}
    NOP ;;
{% else %}
    B {{ prefix }}_wrap ;;
{% endif %}
{{ prefix }}_ready:
{% else %}
    NOP ;;
{% endif %}
{% endmacro %}

{% macro gather_row(id, active, mask) %}
    SET LR2 CR0 ; SET LR5 CR0 ;;
{% if active > 1 %}
    INC LR5 {{ active - 1 }} ;;
{% endif %}
{{ id }}_element:
    SET LR6 LR3 ; SET LR7 CR0 ; SET LR8 LR4 ;;
{% if in0_d0 > 1 %}
{{ id }}_unflatten:
    BLT.S LR6 {{ cr.in0_d1 }} {{ id }}_group ;;
    SUB LR6 LR6 {{ cr.in0_d1 }} ; INC LR7 1 ; B {{ id }}_unflatten ;;
{% endif %}
{% set group = 32 if in0_d0 == 4 else 64 %}
{{ id }}_group:
    SET LR0 CR0 ;;
{% if group == 32 and 32 < in0_d1 <= 256 %}
{# Peel the binary digits of the physical row within this depth slice. #}
    INC LR0 {{ 128 if in0_d1 > 128 else 64 if in0_d1 > 64 else 32 }} ;;
{% for step in [128, 64, 32] %}
{% if in0_d1 > step %}
    BLT.S LR6 LR0 {{ id }}_skip_{{ step }} ;;
    DEC LR6 {{ step }} ; INC LR8 {{ step // 32 }} ;;
{{ id }}_skip_{{ step }}:
    DEC LR0 {{ step // 2 if step > 32 else 32 }} ;;
{% endif %}
{% endfor %}
{% elif in0_d1 > group %}
    INC LR0 {{ group }} ;;
{{ id }}_group_step:
    BLT.S LR6 LR0 {{ id }}_lane ;;
    DEC LR6 {{ group }} ; {% if group == 32 %}INC LR8 1{% else %}ADD LR8 LR8 {{ cr.group_rows }}{% endif %} ; B {{ id }}_group_step ;;
{{ id }}_lane:
    SET LR0 CR0 ;;
{% endif %}
{# Compute x + y*d0 with a statically sized binary shift/add. #}
{% for bit in range(11) %}
{% if (in0_d0 // (2 ** bit)) % 2 %}
    ADD LR7 LR7 LR6 ;;
{% endif %}
{% if in0_d0 >= 2 ** (bit + 1) %}
    ADD LR6 LR6 LR6 ;;
{% endif %}
{% endfor %}
{% if group * in0_d0 > 128 %}
    INC LR0 128 ;;
{{ id }}_row_step:
    BLT.S LR7 LR0 {{ id }}_load ;;
    DEC LR7 128 ; INC LR8 1 ; B {{ id }}_row_step ;;
{% endif %}
{{ id }}_load:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR0 CR0 ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; BEQ LR2 LR5 {{ id }}_add ;;
    INC LR2 1 ;
    {{ advance(id, 'LR3', 'LR4', (out0_d0 * out0_d1) // in0_d2, 'column' if (out0_d0 * out0_d1) % in0_d2 else 0) }}
    B {{ id }}_element ;;
{{ id }}_add:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

batch:
    SET LR9 CR0 ; SET LR10 LR15 ; SET LR6 CR0 ;;
{% set depth_rows = ((in0_d1 + 63) // 64) * ((64 * in0_d0 + 127) // 128) %}
{% for bit in range(18) %}
{% if (depth_rows // (2 ** bit)) % 2 %}
    ADD LR6 LR6 LR10 ;;
{% endif %}
{% if depth_rows >= 2 ** (bit + 1) %}
    ADD LR10 LR10 LR10 ;;
{% endif %}
{% endfor %}
    SET LR10 LR6 ;;
batch_normalize:
    BLT.S LR10 {{ cr.depth_span }} batch_ready ;;
    SUB LR10 LR10 {{ cr.depth_span }} ; INC LR9 1 ; B batch_normalize ;;
batch_ready:
    SET LR12 CR0 ;;
row:
    SET LR3 LR9 ; SET LR4 LR10 ;;
{% if out0_d2 >= 128 %}
{% if out0_d2 >= 256 %}
    SET LR11 CR0 ;;
    INC LR11 {{ out0_d2 // 128 }} ;;
full_row:
{% endif %}
    {{ gather_row('full', 128, cr.one ~ '.H') }}
{% if out0_d2 >= 256 %}
    DEC LR11 1 ;;
    BEQ LR11 CR0 full_done ;;
    {{ advance('block', 'LR3', 'LR4', (out0_d0 * out0_d1) // in0_d2, 'column' if (out0_d0 * out0_d1) % in0_d2 else 0) }}
    B full_row ;;
full_done:
{% endif %}
{% endif %}
{% if out0_d2 % 128 %}
{% if out0_d2 >= 128 %}
    {{ advance('tail', 'LR3', 'LR4', (out0_d0 * out0_d1) // in0_d2, 'column' if (out0_d0 * out0_d1) % in0_d2 else 0) }}
{% endif %}
    {{ gather_row('partial', out0_d2 % 128, cr.tail ~ '.L') }}
{% endif %}
    INC LR12 1 ;;
    BEQ LR12 LR13 next_batch ;;
    {{ advance('next_row', 'LR9', 'LR10', 0, out0_d0) }}
    B row ;;
next_batch:
    INC LR15 1 ;;
    BLT.S LR15 LR14 batch ;;
    HALT ;;
