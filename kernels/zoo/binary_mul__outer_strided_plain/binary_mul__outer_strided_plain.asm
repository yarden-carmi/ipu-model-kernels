{% set n = out0_d2 %}
{% set blocks = (n + 127) // 128 %}
{% set pairs = (out0_d3 + 1) // 2 %}
{% set outblocks = (2*n + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR12 {{ pairs - 1 }} ; INC LR14 {{ out0_d1 - 1 }} ; SUB LR15 LR13 {{ cr.batch_stride }} ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ;;
head:
    SET LR5 CR0 ;;
pair:
{% if n >= 128 and n % 128 == 0 and blocks <= 16 %}
{% for i in range(2 * blocks) %}
    SET LR6 LR3 ;;
    INC LR6 {{ i }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endfor %}
{% else %}
{% for ob in range(outblocks) %}
{% for slot in range(2) %}
{% for b in range(blocks) %}
{% set start = slot*n+b*128 %}
{% set lo = [start, ob*128] | max %}
{% set hi = [start+([128,n-b*128]|min), (ob+1)*128] | min %}
{% if hi > lo %}
    SET LR6 LR3 ;;
    INC LR6 {{ slot*blocks+b }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% for x in range(lo,hi,8) %}
    SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; SET LR10 {{ cr.indices_lo }} ;;
    SET LR11 {{ cr.indices_hi }} ; ADDBI LRD8 {{ x-start }} ;;
    ADDBI LRD10 {{ x-ob*128 }} ;;
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% endfor %}
{% endif %}
{% endfor %}
{% endfor %}
    INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail if ob == outblocks-1 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endfor %}
{% endif %}
    INC LR3 {{ 2*blocks }} ; INC LR5 1 ; BLT.S LR5 LR12 pair ;;
    INC LR4 1 ; BLT.S LR4 LR14 head ;;
    ADD LR2 LR2 {{ cr.batch_stride }} ; BLT.S LR2 LR15 batch ;;
    HALT ;;
