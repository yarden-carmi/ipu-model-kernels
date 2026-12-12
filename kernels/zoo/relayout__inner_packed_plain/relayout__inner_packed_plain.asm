{# Each nine-item input group occupies a 1024-element-aligned span. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR13 CR0 ;;
plane:
    SET LR10 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR11 CR0 ;;
item:
    SET LR1 LR8 ; SET LR5 LR14 ; SET LR6 CR0 ;;
{% if in0_d3 == 64 or (in0_d3 % 128 == 0 and in0_d3 <= 4096) %}
    ADD LR1 LR1 LR12 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for j in range((in0_d3 + 127) // 128) %}
{% if not loop.first %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.width_tail }}{% else %}{{ cr.full_ds }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endfor %}
{% else %}
    ADD LR1 LR1 LR12 ;;
chunk:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
element:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.limit128 }} no_carry ;;
    SET LR5 CR0 ; INC LR1 1 ;;
no_carry:
    INC LR6 1 ; BLT.S LR6 {{ cr.column_limit }} more_element ;;
    B finish_chunk ;;
more_element:
    BLT.S LR3 {{ cr.limit128 }} element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; B chunk ;;
finish_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endif %}
    INC LR10 1 ; INC LR11 1 ;;
    INC LR14 {{ in0_d3 % 128 }} ; INC LR12 {{ in0_d3 // 128 }} ;;
    BLT.S LR14 {{ cr.limit128 }} item_no_carry ;;
    DEC LR14 128 ; INC LR12 1 ;;
item_no_carry:
    BLT.S LR11 {{ cr.pack_limit }} item_no_group ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    ADD LR8 LR8 {{ cr.source_rows }} ;;
item_no_group:
    BLT.S LR10 {{ cr.row_count }} item ;;
    {# Jump to the next plane's first group after a partial group. #}
{% if in0_d2 % 9 %}
    ADD LR8 LR8 {{ cr.source_rows }} ;;
{% endif %}
    INC LR13 1 ; BLT.S LR13 {{ cr.planes }} plane ;;
    HALT ;;
