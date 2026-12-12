    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR3 {{ cr.last_lane }} ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; BNE {{ cr.n }} LR9 row ;;
    BNE LR10 LR9 row ;;
    BEQ {{ cr.pair_misalignment }} CR0 pair8_start ;;
{% macro pair_loop(label, step) %}
{{ label }}_start:
{% if step == 8 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR6 ;;
{% endif %}
    BEQ LR2 {{ cr.final_block_start }} {{ label }}_tail_limit ;;
{{ label }}_row:
    # All input and output boundaries are aligned to the batch size.
{% for i in range(step) %}
{% if step == 8 and i < 4 %}
{% if i == 0 %}
    MULT.RC.VE LR1 CR1 0 LR6 {{ cr.scalar }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.H ; ADD LR11 LR1 LR9 ; INC LR2 {{ step }} ;;
{% elif i == 1 %}
    MULT.RC.VE LR11 CR1 0 LR6 {{ cr.scalar }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.H ; INC LR1 4 ; INC LR4 1 ; SET LR10 LR9 ;;
{% elif i == 2 %}
    # Start at lane 2 and mask two lanes to select the pair at 4:5.
    MULT.RC.VE LR11 CR1 0 LR9 {{ cr.full }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.full }}.H ; INC LR1 2 ; INC LR4 1 ; INC LR10 1 ;;
{% else %}
    # Start at lane 3 and mask three lanes to select the pair at 6:7.
    MULT.RC.VE LR11 CR1 0 LR10 {{ cr.tail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.tail }}.H ; INC LR11 1 ; INC LR1 2 ; INC LR4 1 ;;
{% endif %}
{% else %}
    MULT.EE LR1 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; ADD LR11 LR1 CR1{% if i == 0 %} ; INC LR2 {{ step }}{% else %} ; INC LR4 1{% endif %}{% if i == step - 1 %} ; INC LR7 {{ step }}{% endif %} ;;
    MULT.EE LR11 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.scalar }}.L ; INC LR1 2{% if i == step - 1 %} ; INC LR12 {{ step }} ; INC LR14 {{ step }} ; BEQ LR7 LR8 {{ label }}_group{% endif %} ;;
{% endif %}
{% endfor %}
    BEQ LR14 LR15 {{ label }}_packed ;;
{{ label }}_continue:
    BEQ LR12 LR13 {{ label }}_plane ;;
{{ label }}_output:
    # Compare the current lane before incrementing. The block limit also
    # handles a short final store, so no per-result rows check is needed.
    INC LR4 1 ; BLT.S LR4 LR3 {{ label }}_row ;;
    BNE LR2 {{ cr.rows }} {{ label }}_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
{{ label }}_plane:
    SET LR12 CR0 ;;
    BEQ LR7 CR0 {{ label }}_output ;;
    SET LR14 CR0 ;;
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {% if step == 8 %}LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR6 ; {% endif %}BEQ CR0 CR0 {{ label }}_output ;;
{{ label }}_packed:
    SET LR14 CR0 ;;
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {% if step == 8 %}LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR6 ; {% endif %}BEQ CR0 CR0 {{ label }}_continue ;;
{{ label }}_group:
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {% if step == 8 %}LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR6 ; {% endif %}BEQ CR0 CR0 {{ label }}_continue ;;
{{ label }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR4 CR0 ;;
    INC LR5 1 ; BNE LR2 {{ cr.final_block_start }} {{ label }}_row ;;
{{ label }}_tail_limit:
    SET LR3 {{ cr.tail_last_lane }} ; BEQ CR0 CR0 {{ label }}_row ;;
{% endmacro %}
{{ pair_loop('pair', 1) }}
{{ pair_loop('pair8', 8) }}
row:
    MULT.EE LR1 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.scalar }}.L ; SET LR3 CR1 ; INC LR7 1 ; BEQ LR7 {{ cr.group }} first_group ;;
    BEQ LR1 {{ cr.last_lane }} first_wrap ;;
    INC LR1 1 ;;
first_continue:
    BEQ LR3 {{ cr.n }} row_done ;;
element:
    MULT.EE LR1 CR1 0 LR6 {{ cr.scalar }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.scalar }}.L ; INC LR3 1 ; INC LR7 1 ; BEQ LR7 {{ cr.group }} group_wrap ;;
    BEQ LR1 {{ cr.last_lane }} wrap ;;
    INC LR1 1 ; BLT.S LR3 {{ cr.n }} element ;;
    BEQ CR0 CR0 row_done ;;
first_wrap:
    SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 first_continue ;;
first_group:
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ CR0 CR0 first_continue ;;
group_wrap:
    SET LR7 CR0 ; SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BLT.S LR3 {{ cr.n }} element ;;
    BEQ CR0 CR0 row_done ;;
wrap:
    SET LR1 CR0 ; INC LR0 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BLT.S LR3 {{ cr.n }} element ;;
row_done:
    INC LR4 1 ; INC LR2 1 ; BEQ LR4 {{ cr.last_lane }} store_full ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR4 CR0 ;;
    INC LR5 1 ; BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
