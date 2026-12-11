// Gather the first addend directly from the packed storage. The view's
// linear index is a + d0*b + (d0*d1)*c in the original storage order.
{% macro store(mask) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; SET LR10 LR1 ; INC LR1 1 ;;
{% endmacro %}
    INC LR13 128 ;;
plane:
    SET LR5 LR3 ; SET LR4 {{ cr.dims }}.H ;;
line:
    SET LR6 LR5 ; SET LR7 CR0 ; SET LR15 CR0 ;;
    SET LR12 {{ cr.tail }}.H ; SET LR2 CR0 ;;
origin:
    BLT.S LR6 {{ cr.storage_dims }}.L origin_row ;;
    SUB LR6 LR6 {{ cr.storage_dims }}.L ; INC LR7 1 ; B origin ;;
origin_row:
    SET LR8 LR6 ;;
{% set pitch = ((in0_d1 + 63) // 64) * ((in0_d0 + 1) // 2) %}
{% for bit in range(20) %}
{% if (pitch // (2 ** bit)) % 2 %}
    ADD LR15 LR15 LR8 ;;
{% endif %}
{% if pitch >= 2 ** (bit + 1) %}
    ADD LR8 LR8 LR8 ;;
{% endif %}
{% endfor %}
gather:
    SET LR8 LR7 ; SET LR9 CR0 ; SET LR10 LR15 ;;
{% if in0_d0 <= 32 %}
{% for i in range(in0_d0 - 1) %}
    BLT.S LR8 {{ cr.storage_dims }}.H split_group ;;
    SUB LR8 LR8 {{ cr.storage_dims }}.H ; INC LR9 1 ;;
{% endfor %}
{% else %}
unflatten:
    BLT.S LR8 {{ cr.storage_dims }}.H split_group ;;
    SUB LR8 LR8 {{ cr.storage_dims }}.H ; INC LR9 1 ; B unflatten ;;
{% endif %}
split_group:
{% if in0_d1 > 64 %}
    BLT.S LR8 {{ cr.full_group }}.H lane ;;
    DEC LR8 64 ; ADD LR10 LR10 {{ cr.step_packed }}.H ; B split_group ;;
lane:
{% endif %}
{% for bit in range(13) %}
{% if (in0_d0 // (2 ** bit)) % 2 %}
    ADD LR9 LR9 LR8 {% if bit < 12 and in0_d0 >= 2 ** (bit + 1) %}; ADD LR8 LR8 LR8{% endif %} ;;
{% elif in0_d0 >= 2 ** (bit + 1) %}
    ADD LR8 LR8 LR8 ;;
{% endif %}
{% endfor %}
{% if (in0_d0 + 1) // 2 <= 32 %}
{% for i in range((in0_d0 - 1) // 2) %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ;;
{% endfor %}
{% else %}
packed_row:
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ; B packed_row ;;
{% endif %}
load:
    LD.MULT R0 LR10 {{ cr.in0 }} ; ADD LR6 LR6 {{ cr.step_packed }}.L ; ADD LR7 LR7 {{ cr.view_jump }} ; ADD LR15 LR15 LR14 ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; DEC LR12 1 ;;
    INC LR2 1 ; BEQ LR12 CR0 tail ;;
    BLT.S LR2 LR13 wrap ;;
    {{ store('CR15.L') }}
    SET LR2 CR0 ;;
wrap:
    BLT.S LR6 {{ cr.storage_dims }}.L gather ;;
    SUB LR6 LR6 {{ cr.storage_dims }}.L ; INC LR7 1 ; SUB LR15 LR15 {{ cr.row_wrap }} ; B gather ;;
tail:
    {{ store(cr.tail ~ '.L') }}
    ADD LR5 LR5 {{ cr.dims }}.L ; DEC LR4 1 ;;
    BNE LR4 CR0 line ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.dims }}.L plane ;;
    HALT ;;
