{% set ds = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro store(active=ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ active }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR12 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR13 {{ cr.out0_d1 }} ;;
head:
    SET LR5 LR3 ; SET LR8 {{ cr.out0_d2 }} ;;
group:
    SET LR9 CR0 ; SET LR12 {{ cr.group_rows }} ;;
    INC LR9 16 ; SET LR11 CR0 ;;
position:
    SET LR6 LR5 ; SET LR7 LR4 ; SET LR10 {{ cr.out0_d3 }} ;;
load:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
segment:
    {# A segment ends at the first source-row, output-row or head boundary. #}
    SET LR14 LR10 ; BLE.S LR7 LR11 output_limit ;;
    SUB LR14 LR15 LR7 ; B segment_cap ;;
output_limit:
    SUB LR14 LR15 LR11 ;;
segment_cap:
    BLE.S LR14 LR10 segment_ready ;;
    SET LR14 LR10 ;;
segment_ready:
    SUB LR10 LR10 LR14 ; DEC LR7 1 ; DEC LR11 1 ;;
lane:
    MULT.EE LR7 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM.FIRST LR11 {{ cr.ds_pair }}.H ; INC LR7 1 ; INC LR11 1 ; DEC LR14 1 ; BGT.S LR14 CR1 lane ;;
    INC LR7 1 ; INC LR11 1 ;;
    BNE LR11 LR15 check_position ;;
    {{ store() }}
    SET LR11 CR0 ;;
check_position:
    BEQ LR10 CR0 next_position ;;
    BNE LR7 LR15 segment ;;
    SET LR7 CR0 ; INC LR6 1 ; B load ;;
next_position:
    DEC LR8 1 ; DEC LR9 1 ; ADD LR5 LR5 {{ cr.ic }} ;;
    BEQ LR8 CR0 flush ;;
    BNE LR9 CR0 position ;;
flush:
    BEQ LR12 CR0 group_done ;;
    BEQ LR11 CR0 empty_rows ;;
    BNE LR9 CR0 partial_group ;;
    {{ store(cr.tail_ds ~ '.L') }}
    B empty_rows ;;
partial_group:
    {{ store(cr.tail_ds ~ '.H') }}
empty_rows:
    BEQ LR12 CR0 group_done ;;
    {{ store(cr.empty_ds ~ '.L') }}
    B empty_rows ;;
group_done:
    BNE LR8 CR0 group ;;
    DEC LR13 1 ; ADD LR4 LR4 {{ cr.out0_d3 }} ;;
    BEQ LR13 CR0 next_batch ;;
head_carry:
    BLT.S LR4 LR15 head ;;
    SUB LR4 LR4 LR15 ; INC LR3 1 ; B head_carry ;;
next_batch:
    SUB LR5 LR5 LR3 ;;
    ADD LR2 LR2 LR5 ;;
    BLT.S LR2 {{ cr.input_rows }} batch ;;
    HALT ;;
