{# Transpose the packed height/width plane, one output height at a time. #}
{% set pack = 128 // in0_d2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
plane:
    SET LR12 CR0 ; SET LR14 {{ cr.idxlo }} ; SET LR15 {{ cr.idxhi }} ;;
    ADDBI LRD14 -7 ;;
height:
{% for chunk in range((in0_d3 + 127) // 128) %}
    SET LR8 {{ cr.idxlo }} ; SET LR9 {{ cr.idxhi }} ;;
    ADDBI LRD8 -7 ;;
{% for group in range((in0_d3 + pack - 1) // pack) %}
{% set lo = [chunk * 128, group * pack]|max %}
{% set hi = [(chunk + 1) * 128, (group + 1) * pack, in0_d3]|min %}
{% if hi > lo %}
    SET LR2 LR11 ; SET LR6 LR14 ; SET LR7 LR15 ;;
    {% if group %}INC LR2 {{ group }} ;;{% endif %}
    {% if lo - group * pack %}ADDBI LRD6 {{ (lo - group * pack) * in0_d2 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for i in range(hi - lo) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 {% if i %}; ADDBI LRD6 {{ in0_d2 }}{% endif %}{% if lo + i > chunk * 128 %} ; ADDBI LRD8 1{% endif %} ;;
{% endfor %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.single_tail if chunk == (in0_d3 - 1) // 128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    ADDBI LRD14 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.h_last }} height ;;
    ADD LR11 LR11 {{ cr.plane_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.plane_limit }} plane ;;
    HALT ;;
