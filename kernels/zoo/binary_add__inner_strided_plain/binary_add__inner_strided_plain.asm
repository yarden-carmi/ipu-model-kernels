# Pack pairs of input rows into a reusable tile. Only the live feature
# halves are packed; the external tensors keep their original layouts.
{% macro tile(tag, last) %}
    SET LR2 LR5 ; SET LR1 CR0 ; SET LR6 {{ cr.full_pack_stop }} ; LD.MULT R0 LR5 {{ cr.in2 }} ;;
{% if last %}
    DEC LR6 1 ;;
{% endif %}
    DEC LR1 1 ;;
pack_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; INC LR2 2 ; INC LR1 1 ; LD.MULT R0 LR2 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR10 ; INC LR2 2 ; LD.MULT R0 LR2 {{ cr.in2 }} ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in2 }}.L {{ cr.packed }} LR1 ; BLT.S LR1 LR6 pack_{{ tag }} ;;
    SET LR7 LR11 ; SET LR4 LR14 ; SET LR5 LR2 ;;
feature_{{ tag }}:
    SET LR1 CR0 ; SET LR9 LR8 ; SET LR6 {{ cr.full_pack_stop }} ; LD.MULT R0 LR1 {{ cr.packed }} ;;
{% if last %}
    DEC LR6 1 ;;
{% endif %}
gather_{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.RESHAPE LRD6 LRD8 6 ; INC LR1 1 ; ADD LR9 LR9 LR10 ; LD.MULT R0 LR1 {{ cr.packed }} ; BLT.S LR1 LR6 gather_{{ tag }} ;;
{% if last %}
    LD.MULT R0 LR5 {{ cr.in2 }} ; INC LR1 63 ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.one }}.L ; INC LR1 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR1 {{ cr.one }}.L ; ADD LR12 LR4 {{ cr.out_replica }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% else %}
    ADD LR12 LR4 {{ cr.out_replica }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR4 {{ out0_d2 // 128 }} ; INC LR13 1 ; ADDBI LRD6 1 ; BLT.S LR13 {{ cr.features_limit }} feature_{{ tag }} ;;
{% endmacro %}

channel:
    SET LR5 LR3 ; SET LR13 CR0 ;;
{% for block in range(out0_d2 // 128 - 1) %}
    {{ tile('full' ~ block, false) }}
    INC LR14 1 ; SET LR13 CR0 ;;
{% endfor %}
    {{ tile('tail', true) }}
    ADD LR14 LR4 {{ cr.out_replica }} ;;
{% if out0_d2 > 128 %}
    DEC LR14 {{ out0_d2 // 128 - 1 }} ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR15 channel ;;
    HALT ;;
