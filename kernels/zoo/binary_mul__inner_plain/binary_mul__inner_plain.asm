{% set full = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro full_row(control) %}
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; INC LR1 1 ; INC LR3 1 {{ control }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR5 1 ;;
    LD.LUT 0 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 1 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 2 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 3 CR0 LR5 ; INC LR5 1 ;;
    LD.LUT 4 CR0 LR5 ; INC LR5 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
{% if in0_d3 == 80 %}
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
{% else %}
    {{ product(cr.ic, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.oc, 'ADD') }}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ; SET LR9 CR1 ; SET LR11 CR0 ;;
batch:
    SET LR8 CR1 ; SET LR10 LR11 ;;
plane:
    SET LR7 CR1 ; SET LR1 LR10 ;;
    DEC LR1 1 ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense_plane ;;
group:
{% if in0_d3 == 512 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ;;
    {% for i in range(3) %}
    {{ full_row('') }}
    {% endfor %}
{% else %}
    SET LR2 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; BEQ {{ cr.plane_rows }} CR1 last_row ;;
row:
    {{ full_row('; INC LR2 1 ; BLT.S LR2 LR15 row') }}
{% endif %}
last_row:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
    INC LR7 1 ; BLT.S LR7 LR12 group ;;
    B plane_done ;;
dense_plane:
    SET LR2 CR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; BEQ LR0 CR0 dense_last ;;
dense_loop:
    {{ full_row('; INC LR2 1 ; BLT.S LR2 LR0 dense_loop') }}
dense_last:
    MULT.RC.VE LR14 LR14 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
plane_done:
    ADD LR10 LR10 {{ cr.h }} ; INC LR8 1 ; BLT.S LR8 {{ cr.planes }} plane ;;
    ADD LR11 LR11 LR6 ; INC LR9 1 ; BLT.S LR9 LR13 batch ;;
    HALT ;;
