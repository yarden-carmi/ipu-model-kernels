{% set L = in0_d3 %}
{% set chunks = (L + 127) // 128 %}
{% set outchunks = (2 * L + 127) // 128 %}
{% macro move(src, dst, length) %}
    SET LR14 {{ cr.indices_lo }} ; SET LR15 LR11 ; SET LR12 {{ cr.indices_lo }} ;;
    SET LR13 LR11 ; ADDBI LRD14 {{ src }} ;; ADDBI LRD12 {{ dst }} ;;
    {% for i in range(length // 8) %}
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0{% if i %} ; ADDBI LRD14 8 ; ADDBI LRD12 8{% endif %} ;;
    {% endfor %}
    {% if length % 8 %}
    SET LR14 {{ cr.indices_lo }} ; SET LR15 LR11 ; SET LR12 {{ cr.indices_lo }} ;;
    SET LR13 LR11 ; ADDBI LRD14 {{ (src + (length // 8)*8 - (8-length%8)) % 256 }} ;; ADDBI LRD12 {{ (dst + (length // 8)*8 - (8-length%8)) % 256 }} ;;
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 {{ 8-length%8 }} ;;
    {% endif %}
{% endmacro %}
{% if L == 64 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
pack64:
    SET LR14 {{ cr.indices_lo }} ; SET LR15 LR11 ; SET LR12 {{ cr.indices_lo }} ;;
    SET LR13 LR11 ;;
    {% for i in range(8) %}
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0{% if i %} ; ADDBI LRD14 8 ; ADDBI LRD12 8{% endif %}{% if i == 7 %} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
    {% endfor %}
    SET LR14 {{ cr.indices_lo }} ; SET LR15 LR11 ; SET LR12 {{ cr.indices_lo }} ;;
    SET LR13 LR11 ;; ADDBI LRD12 64 ;;
    {% for i in range(8) %}
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD12 0{% if i %} ; ADDBI LRD14 8 ; ADDBI LRD12 8{% endif %}{% if i == 6 %} ; INC LR2 1{% endif %}{% if i == 7 %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 LR10 pack64{% endif %} ;;
    {% endfor %}
    HALT ;;
{% elif L % 128 == 0 and in0_d2 % 2 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
plane_stream:
    SET LR4 CR0 ;;
    {% if chunks <= 32 %}
    {% for c in range(chunks) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% for c in range(chunks) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
chunk_stream:
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR9 chunk_stream ;;
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR4 CR0 ;;
zero_stream:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 LR10 zero_stream ;;
    {% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane_stream ;;
    HALT ;;
{% elif L % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR1 1 ;;
stream:
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.body_limit }} stream ;;
    MULT.VE LR0 {{ cr.coeffc }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ; DEC LR1 1 ;;
plane:
    SET LR4 CR0 ;;
group:
    {% for r in range(outchunks) %}
    {% for s in [0,1] %}
    {% set lo = [s*L, r*128] | max %}
    {% set hi = [(s+1)*L, (r+1)*128] | min %}
    {% if hi > lo %}
    {% for c in range(chunks) %}
    {% set a = [lo-s*L, c*128] | max %}
    {% set b = [hi-s*L, (c+1)*128] | min %}
    {% if b > a %}
    {% if s == 1 and in0_d2 % 2 %}BEQ LR4 {{ cr.last_group }} skip_{{r}}_{{c}} ;;
    {% endif %}
    SET LR5 LR2 ;; INC LR5 {{ s*chunks+c }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ move(a-c*128, s*L+a-r*128, b-a) }}
    {% if s == 1 and in0_d2 % 2 %}skip_{{r}}_{{c}}:
    {% endif %}
    {% endif %}
    {% endfor %}
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    INC LR2 {{ 2*chunks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.last_group }} group ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
