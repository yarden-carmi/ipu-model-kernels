{% set n = in0_d2 %}
{% set ir = (n + 127) // 128 %}
{% set nr = (2*n + 127) // 128 %}
{% macro pair(count) %}
{% for j in range(nr) %}
{% set pos = j*128 %}
{% set valid = [128, [count*n-pos, 0]|max]|min %}
{% if valid > 0 %}
{% set row = pos // n %}
{% set off = pos % n %}
{% set first = row*ir + off//128 %}
    SET LR2 LR6 ; SET LR5 CR0 ;;
    INC LR2 {{ first }} ; INC LR5 {{ off % 128 }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if valid == 128 and n-off == 64 and off % 128 == 0 %}
    SET LR2 LR6 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ;;
    INC LR2 {{ ir }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR3 ;;
{% else %}
{% if valid > 128 - off % 128 and valid <= n - off %}
{% set nextpos = pos + 128 - off % 128 %}
{% set nextrow = nextpos // n %}
{% set nextoff = nextpos % n %}
    SET LR2 LR6 ;;
    INC LR2 {{ nextrow*ir + nextoff//128 }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR4 ;;
{% endif %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if valid > n - off %}
{% set remaining = valid - (n-off) %}
    SET LR2 LR6 ; SET LR10 {{ cr.src_lo }} ;;
    INC LR2 {{ ir }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR11 {{ cr.src_hi }} ; SET LR12 {{ cr.dst_lo }} ;;
    SET LR13 {{ cr.dst_hi }} ;;
{% for k in range(remaining // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if k > 0 %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% endif %} ;;
{% endfor %}
{% endif %}
{% endif %}
{% else %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {% if valid == 128 %}{{ cr.full }}{% elif count == 1 %}{{ cr.odd_tail }}{% else %}{{ cr.tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR4 128 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
    INC LR3 2 ;;
outer:
{% if in0_d1 // 2 > 0 %}
    SET LR9 CR0 ;;
pairs:
{{ pair(2) }}
    INC LR6 {{ 2*ir }} ; INC LR9 1 ; BLT.S LR9 {{ cr.pairs }} pairs ;;
{% endif %}
{% if in0_d1 % 2 %}
{{ pair(1) }}
    INC LR6 {{ ir }} ;;
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.outer }} outer ;;
    HALT ;;
