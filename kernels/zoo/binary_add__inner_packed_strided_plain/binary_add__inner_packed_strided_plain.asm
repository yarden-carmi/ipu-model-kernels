{# In each output batch the view visits backing offsets b + d0*(y+d1*x).
   The two columns of a packed group are consecutive in that walk. #}
{% set fast = 128 % (4 * in0_d0) == 0 and (in0_d1 * in0_d2) % 128 == 0 and (out0_d1 * (2 - out0_d2 % 2)) % 4 == 0 %}
{% set padding0 = (-in0_d1 * in0_d2) % 128 %}
{% set advance = 4 * in0_d0 %}
{% macro fast_row(mask, width, label) %}
    SET LR7 {{ cr.dst_four }} ; SET LR11 CR0 ; SET LR15 CR0 ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
    INC LR15 {{ width - 4 }} ;;
{{ label }}_load:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
{{ label }}_reshape:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD6 4 ; INC LR11 4 ;;
    {# LR12 is one chunk ahead so the branch can share the cursor update. #}
    ADDBI LRD2 {{ advance }} ; INC LR12 {{ advance }} ; ADDBI LRD6 4 ; BLT.S LR12 LR8 {{ label }}_more ;;
    SET LR12 CR0 ; SET LR3 LR1 ; INC LR13 1 ;;
    INC LR12 {{ advance }} ; ADDB LRD2 LR9 ; BLE.S LR11 LR15 {{ label }}_load ;;
    B {{ label }}_add ;;
{{ label }}_more:
    BLE.S LR11 LR15 {{ label }}_reshape ;;
{{ label }}_add:
    MULT.VE LR8 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
{% macro add_row(mask, width, label) %}
{% if fast %}
    {{ fast_row(mask, width, label) }}
{% else %}
    SET LR7 CR0 ; SET LR15 CR0 ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
    DEC LR7 1 ; INC LR15 {{ width - 1 }} ;;
{{ label }}_gather:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
    INC LR7 1 ; MULT.EE LR12 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR11 {{ in0_d0 }} ;;
    INC LR12 {{ in0_d0 }} ;;
{{ label }}_batch_wrap:
    BLT.S LR11 {{ cr.backing_batch }} {{ label }}_row_wrap ;;
    SUB LR11 LR11 {{ cr.backing_batch }} ; INC LR12 {{ padding0 }} ; B {{ label }}_batch_wrap ;;
{{ label }}_row_wrap:
    BLT.S LR12 LR8 {{ label }}_next ;;
    DEC LR12 128 ; INC LR13 1 ; B {{ label }}_row_wrap ;;
{{ label }}_next:
    BLT.S LR7 LR15 {{ label }}_gather ;;
    MULT.VE LR8 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endif %}
{% endmacro %}
{% macro group(columns, mask, label) %}
{% set length = columns * out0_d1 %}
{% set full = (length - 1) // 128 %}
{% if full %}
    SET LR14 CR0 ; SET LR4 CR0 ;;
    INC LR14 {{ full }} ;;
{{ label }}_full:
    {{ add_row(cr.full ~ '.L', 128, label ~ '_full') }}
    INC LR4 1 ;;
    BLT.S LR4 LR14 {{ label }}_full ;;
{% endif %}
    {{ add_row(mask, (length - 1) % 128 + 1, label ~ '_tail') }}
{% set padding = (2 * out0_d1 + 127) // 128 - (length + 127) // 128 %}
{% if padding %}
    SET LR14 CR0 ; SET LR4 CR0 ;;
    INC LR14 {{ padding }} ;;
{{ label }}_padding:
    {# An absent second slot contains only padding. #}
    MULT.VE LR8 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR4 1 ;;
    BLT.S LR4 LR14 {{ label }}_padding ;;
{% endif %}
{% endmacro %}

    INC LR8 128 ;;
batch:
{% if fast %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR3 LR1 ;;
    ADDB LRD2 LR9 ; INC LR12 {{ advance }} ;;
{% else %}
    SET LR11 LR9 ; SET LR12 LR9 ; SET LR13 CR0 ;;
initial_batch_wrap:
    BLT.S LR11 {{ cr.backing_batch }} initial_row_wrap ;;
    SUB LR11 LR11 {{ cr.backing_batch }} ; INC LR12 {{ padding0 }} ; B initial_batch_wrap ;;
initial_row_wrap:
    BLT.S LR12 LR8 groups ;;
    DEC LR12 128 ; INC LR13 1 ; B initial_row_wrap ;;
{% endif %}
groups:
{% if out0_d2 >= 2 %}
    SET LR10 CR0 ;;
pair:
    {{ group(2, cr.pair_tail ~ '.L', 'pair') }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.pair_count }} pair ;;
{% endif %}
{% if out0_d2 % 2 %}
    {{ group(1, cr.tail ~ '.L', 'odd') }}
{% endif %}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.batch_count }} batch ;;
    HALT ;;
