{% if in0_d3 < 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
plane:
    SET LR4 CR0 ;;
group:
{% if in0_d3 % 8 == 0 %}
    SET LR14 {{ cr.indices_lo }} ; SET LR15 {{ cr.indices_hi }} ; SET LR10 CR0 ; B first_slot ;;
slot:
    ADDBI LRD14 8 ;;
first_slot:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR12 {{ cr.indices_lo }} ; SET LR13 {{ cr.indices_hi }} ;;
{% for i in range(in0_d3 // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 0
    {% if i %}; ADDBI LRD12 8 ; ADDBI LRD14 8{% endif %} ;;
{% endfor %}
{% else %}
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR10 CR0 ;;
slot:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR12 CR0 ; SET LR13 CR0 ; SET LR11 CR0 ;;
element:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ;;
    ADDBI LRD12 1 ; ADDBI LRD14 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ lr.width }} element ;;
{% endif %}
    INC LR1 1 ; INC LR4 1 ; INC LR10 1 ;;
    BEQ LR4 {{ cr.height }} end_group ;;
    BLT.S LR10 {{ lr.pack }} slot ;;
end_group:
    BEQ LR4 {{ cr.height }} tail_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B group ;;
tail_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ lr.planes }} plane ;;
    HALT ;;
{% else %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 last_chunk ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} chunk ;;
last_chunk:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.groups }} outer ;;
    HALT ;;
{% endif %}
