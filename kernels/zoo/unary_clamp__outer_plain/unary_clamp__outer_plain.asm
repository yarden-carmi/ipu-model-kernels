{% set store_ds = cr.one_full ~ ('.H' if out0_d1 <= 128 else '.L') %}
{% set rows = in0_d0 * in0_d2 * in0_d3 * ((in0_d1 + 127) // 128) %}
{% set packed = in0_d1 <= 8 and hi == 1 and lo == -1 and rows >= 8 %}
// Preserve mixed-range values by clamping positive and negative branches separately.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; DEC LR3 1 ;;
    INC LR13 128 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ;;
{% if packed %}
    SET LR4 LR11 ; SET LR5 LR12 ;;
packed_rows:
    // Gather eight narrow rows at 16-lane offsets, negating on the read.
{% for k in range(8) %}
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ;
{% if loop.first %}
    ACC.ADD.FIRST ; SET LR6 LR11 ; SET LR7 LR12 ;
{% else %}
    ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD6 16 ;
{% endif %}
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ;;
{% endfor %}
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.floor_scalar }}.L {{ cr.work }} LR0 ;;
{% for k in range(8) %}
    MULT.EE LR13 {{ cr.lower_unscaled }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST {% if loop.first %}; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ; SET LR8 CR0{% else %}; INC LR8 16{% endif %} ;;
    MULT.RC.VE LR8 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.floor_scalar }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if loop.last %}; BLT.S LR3 LR14 packed_rows{% endif %} ;;
{% endfor %}
{% endif %}
{% if not packed or rows % 8 %}
row:
{% if hi == 1 and lo == -1 %}
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR13 {{ cr.lower_unscaled }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ; BLT.S LR2 LR15 row ;;
{% else %}
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR13 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR13 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR13 {{ cr.lower }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ store_ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ; BLT.S LR2 LR15 row ;;
{% endif %}
{% endif %}
    HALT ;;
