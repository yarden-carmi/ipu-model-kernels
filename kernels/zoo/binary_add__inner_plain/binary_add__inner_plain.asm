{# A packed output row is filled from scalar input elements. #}
{% macro segment(n, label) %}
{% if n > 0 %}
{% if n <= 32 %}
{% for i in range(n) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full_one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; INC LR4 1 ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.full_one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.full_one }}.H ; ADD LR1 LR1 {{ cr.blocks }} ;;
{% endfor %}
{% else %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ n - 1 }} ;;
{{ label }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full_one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full_one }}.H ; INC LR4 1 ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.full_one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.full_one }}.H ; ADD LR1 LR1 {{ cr.blocks }} ; INC LR5 1 ; BLT.S LR5 LR14 {{ label }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro store(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% endmacro %}
{% macro fullrows(count, prefix) %}
{% if count > 0 %}
{% if count <= 8 %}
{% for i in range(count) %}
    {{ segment(128, prefix ~ '_elements_' ~ i) }}
    {{ store(cr.full_one ~ '.L') }}
{% endfor %}
{% else %}
    SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ count - 1 }} ;;
{{ prefix }}_rows:
    {{ segment(128, prefix ~ '_elements') }}
    {{ store(cr.full_one ~ '.L') }}
    INC LR9 1 ; BLT.S LR9 LR15 {{ prefix }}_rows ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro packed(two, prefix) %}
{% set h = out0_d1 %}
{% set q = h // 128 %}
{% set r = h % 128 %}
    SET LR1 LR11 ;;
    {{ fullrows(q, prefix ~ '_first') }}
{% if r %}
    {{ segment(r, prefix ~ '_first_tail') }}
{% endif %}
{% if two %}
    INC LR2 1 ; INC LR13 1 ; SET LR1 LR11 ;;
{% if r %}
{% set cross = [128 - r, h] | min %}
    {{ segment(cross, prefix ~ '_cross') }}
{% if r + cross == 128 %}
    {{ store(cr.full_one ~ '.L') }}
{% endif %}
{% set remaining = h - cross %}
{% else %}
{% set remaining = h %}
{% endif %}
    {{ fullrows(remaining // 128, prefix ~ '_second') }}
{% if remaining % 128 %}
    {{ segment(remaining % 128, prefix ~ '_second_tail') }}
{% endif %}
{% if (2 * h) % 128 %}
    {{ store(cr.mask_pair ~ '.L') }}
{% endif %}
{% else %}
{% if r %}
    {{ store(cr.mask_pair ~ '.H') }}
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ; DEC LR3 1 ;;
batch:
    SET LR11 LR6 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR7 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% if out0_d2 // 2 > 0 %}
pair:
    {{ packed(true, 'pair') }}
    INC LR2 1 ; INC LR13 1 ; INC LR7 1 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR2 LR15 pair_no_wrap ;;
    SET LR2 CR0 ; SET LR13 CR0 ; INC LR11 1 ;;
    INC LR13 128 ;;
pair_no_wrap:
    BLT.S LR7 {{ cr.pairs }} pair ;;
{% endif %}
{% if out0_d2 % 2 %}
    {{ packed(false, 'odd') }}
{% set zero_rows = (2 * out0_d1 + 127) // 128 - (out0_d1 + 127) // 128 %}
{% if zero_rows > 0 %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full_one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ zero_rows - 1 }} ;;
odd_zero_rows:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR9 1 ; BLT.S LR9 LR15 odd_zero_rows ;;
{% endif %}
{% endif %}
    ADD LR6 LR6 {{ cr.batch_stride }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.batches }} batch ;;
    HALT ;;
