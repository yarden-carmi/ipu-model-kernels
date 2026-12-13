{% macro cell(advance) %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR15 0 LR15 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD12 7 ; ADD LR5 LR5 {{ cr.ic }} {% if advance %}; ADDBI LRD12 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.scale }} ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
batch:
    SET LR3 CR0 ; SET LR4 LR1 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
channel:
    SET LR5 LR4 ; SET LR8 CR0 ;;
row:
{% if in0_d3 <= 32 %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {% for x in range(in0_d3) %}{{ cell(x > 0) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR9 CR0 ;;
tile:
    SET LR10 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR9 1 ; SET LR14 CR0 ;;
    BNE LR9 {{ cr.oc }} full_tile ;;
    SET LR14 {{ cr.last }} ; B gather ;;
full_tile:
    INC LR14 128 ;;
gather:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR15 0 LR15 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD12 7 ; ADD LR5 LR5 {{ cr.ic }} ; INC LR10 1 ;;
    BLT.S LR10 LR14 gather_more ;;
    B store ;;
gather_more:
    ADDBI LRD12 1 ; B gather ;;
store:
    BNE LR9 {{ cr.oc }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
stored:
    BLT.S LR9 {{ cr.oc }} tile ;;
{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d2 }} row ;;
    INC LR3 1 ; ADDBI LRD6 1 ;;
    BLT.S LR3 {{ cr.in0_d1 }} next_channel ;;
    INC LR0 1 ; ADD LR1 LR1 {{ cr.batch_stride }} ;;
    BLT.S LR0 {{ cr.in0_d0 }} batch ;;
    HALT ;;
next_channel:
    SET LR11 LR3 ;;
    INC.MODP2 LR11 CR0 7 ;;
    BNE LR11 CR0 channel ;;
    INC LR4 1 ; SET LR6 CR0 ; SET LR7 CR0 ; B channel ;;
