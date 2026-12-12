{% set chunks = (s0_k + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set active = cr.active ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; DEC LR1 1 ;;
{% for c in range(1, [chunks, 4] | min) %}
    SET LR{{8+c}} {{ 'CR0' if c == 1 else 'LR' ~ (7+c) }} ;;
    INC LR{{8+c}} 128 ;;
{% endfor %}
pixel:
    LD.MULT R0 LR1 {{cr.in1}} ; INC LR1 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{active}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{active}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ;;
{% for c in range(1, [chunks, 4] | min) %}
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR{{8+c}} ; INC LR2 1 ;;
{% endfor %}
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ; DEC LR4 1 {% if chunks == 5 %}; SET LR5 LR2{% endif %} ;;
{% if chunks == 5 %}
    DEC LR5 3 ; INC LR2 1 ;;
{% endif %}
channel:
{% for c in range(chunks) %}
{% if c == 4 %}
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{% endif %}
    MULT.RC.VV {{'LR0' if c in [0,4] else 'LR' ~ (8+c)}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR4 {{full}} ; LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1
{% if c == 0 %} ; INC LR4 1 {% endif %}
{% if loop.last and s0_n > 1 %} ; BLT.S LR4 {{cr.last_channel}} {{'reload' if chunks == 5 else 'channel'}} {% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{active}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; BLT.S LR1 {{cr.end_row}} pixel ;;
    HALT ;;
{% if chunks == 5 and s0_n > 1 %}
reload:
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ; B channel ;;
{% endif %}
