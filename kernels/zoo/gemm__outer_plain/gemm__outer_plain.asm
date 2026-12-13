{% macro digit(first=false) %}
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR12 {{ cr.batches }} ;;
batch:
    SET LR13 {{ cr.height }} ;;
row:
    SET LR14 {{ cr.groups }} ;;
group:
    SET LR9 CR0 ; SET LR10 LR15 ;;
tile:
    SET LR7 LR9 ; SET LR6 LR8 ; SET LR4 LR2 ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for half in range(2) %}
{% if half == 1 and out0_d3 % 2 %}
    BEQ LR14 CR1 skip_second ;;
{% endif %}
    SET LR6 LR8 ; SET LR4 LR2 ; SET LR3 CR0 ;;
{% if half == 1 %}
    ADD LR6 LR6 {{ cr.pitch }} ;;
{% endif %}
    DEC LR3 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
tap{{ half }}:
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ; INC LR3 1 ;;
    {{ digit() }}
    {{ digit() }}
    MULT.RC.VE LR1 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR4 1 ; BEQ LR4 CR1 end{{ half }} ;;
    BLT.S LR3 LR11 tap{{ half }} ;;
    SET LR3 CR0 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    DEC LR3 1 ; B tap{{ half }} ;;
end{{ half }}:
{% endfor %}
{% if out0_d3 % 2 %}
    B skip_second ;;
skip_second:
{% endif %}
{% if out0_d3 % 2 and out0_d1 <= 128 %}
    BEQ LR14 CR1 odd_output ;;
{% endif %}
    BNE LR10 CR1 full_output ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    B output_done ;;
full_output:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    B output_done ;;
{% if out0_d3 % 2 and out0_d1 <= 128 %}
odd_output:
{% if out0_d1 > 64 %}
    BEQ LR10 CR1 odd_zero ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.odd_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    B output_done ;;
odd_zero:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endif %}
output_done:
    INC LR5 1 ; ADD LR9 LR9 {{ cr.weight_stride }} ; DEC LR10 1 ; BNE LR10 CR1 tile ;;
    ADD LR8 LR8 {{ cr.twopitch }} ; DEC LR14 1 ; BNE LR14 CR1 group ;;
{% if out0_d3 % 2 %}
    SUB LR8 LR8 {{ cr.pitch }} ;;
{% endif %}
    DEC LR13 1 ; BNE LR13 CR1 row ;;
    DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
