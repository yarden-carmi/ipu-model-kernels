{# Unpack rows in place, retaining each packed group's physical stride. #}
{% macro segment(row, src, dst, n, tag) %}
    SET LR3 LR8 ; SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ;;
{% for z in range(0, row, 255) %}
    INC LR3 {{ [255, row-z] | min }} ;;
{% endfor %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR6 {{ cr.idxlo }} ; SET LR7 {{ cr.idxhi }} ;;
{% if src %}    ADDBI LRD4 {{ src }} ;; {% endif %}
{% if dst %}    ADDBI LRD6 {{ dst }} ;; {% endif %}
{% if n // 8 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% if n // 8 > 1 %}
{% for j in range(n // 8 - 1) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% endfor %}
{% endif %}
{% endif %}
{% if n % 8 %}
    ADDBI LRD4 {{ (n // 8 and n % 8 or 256-(8-n%8)) }} ; ADDBI LRD6 {{ (n // 8 and n % 8 or 256-(8-n%8)) }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-n%8 }} ;;
{% endif %}
{% endmacro %}
{% macro items(count, prefix) %}
{% for i in range(count) %}
{% for oc in range((in0_d1+127)//128) %}
{% set first = i*in0_d1 + oc*128 %}
{% set length = [128, in0_d1-oc*128] | min %}
{% for sc in range(first//128, (first+length+127)//128) %}
{% set lo = [first, sc*128] | max %}
{% set hi = [first+length, (sc+1)*128] | min %}
    {{ segment(sc, lo-sc*128, lo-first, hi-lo, prefix ~ '_' ~ i ~ '_' ~ oc ~ '_' ~ sc) }}
{% endfor %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail if oc == (in0_d1-1)//128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
{% if in0_d1 == 1 %}
batch_scalar:
    SET LR8 LR1 ; SET LR10 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
scalar:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR10 1 ; BEQ LR10 {{ cr.columns }} scalar_end ;;
    ADDBI LRD4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR8 1 ; INC LR10 1 ; BNE LR10 {{ cr.last_column }} scalar ;;
scalar_end:
    ADD LR1 LR1 {{ cr.batch_rows }} ; DEC LR11 1 ; BNE LR11 CR1 batch_scalar ;;
{% elif in0_d1 % 128 == 0 %}
    SET LR3 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR3 {{ cr.total }} copy ;;
{% else %}
{% set unit = 8 if (8*in0_d1) % 128 == 0 else 16 %}
batch:
    SET LR8 LR1 ; SET LR9 {{ cr.blocks }} ;;
{% if in0_d2 >= 16 %}
group:
{% if unit == 8 %}    SET LR10 CR0 ;; {% endif %}
{% if unit == 8 %}subgroup:{% endif %}
    {{ items(unit, 'full') }}
{% for z in range(0, (unit*in0_d1+127)//128, 255) %}
    INC LR8 {{ [255, (unit*in0_d1+127)//128-z] | min }} ;;
{% endfor %}
{% if unit == 8 %}    INC LR10 1 ; BEQ LR10 CR0 subgroup ;; {% endif %}
    DEC LR9 1 ; BNE LR9 CR1 group ;;
{% endif %}
{% if in0_d2 % 16 %}
    {{ items(in0_d2 % 16, 'tail') }}
{% endif %}
    ADD LR1 LR1 {{ cr.batch_rows }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
{% endif %}
    HALT ;;
