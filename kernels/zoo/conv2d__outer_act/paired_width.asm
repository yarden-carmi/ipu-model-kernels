{# One input scalar contributes to two neighboring output columns. The
   lower and upper halves contain the respective output-channel sums. #}
{% set tail = cr.tail ~ '.L' %}
{% set qt = cr.full ~ '.H' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; DEC LR1 1 ;;
    INC LR6 128 ; INC LR10 64 ;;
    SET LR7 CR1 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR14 255 ; INC LR13 255 ;;
    INC LR14 193 ; INC LR13 1 ; SET LR12 {{ cr.channels }}.L ;;
{# The trailing zero row is at 6 * kw * cin + 2. Slots 1 and 3
   remain zero, so windows around slot 0 isolate either edge tap. #}
    SET LR5 CR0 ; INC LR12 1 ;;
{% for i in range(18) %}    ADD LR5 LR5 LR12 ;;
{% endfor %}
    INC LR5 2 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR6 ; INC LR12 255 ;;
    INC LR12 129 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR12 ;;
pair_y:
    SET LR3 CR0 ;;
pair_x:
    SET LR5 CR0 ; SET LR4 LR3 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
pair_channel:
{% for kx in range(4) %}
{% set src = ['LR10', 'LR13', 'LR13', 'LR14'][kx] %}
{% if kx == 0 %}
    SET LR9 LR4 ; SET LR11 LR2 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% else %}
    INC LR9 1 ; SET LR11 LR2 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% endif %}
{% for d in range(6) %}
{% set dest = 'LR13' if kx == 1 or (kx == 0 and d == 5) or (kx == 2 and d < 5) else 'LR0' %}
    MULT.RC.VE {{ src }} LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {{ 'DEC LR5 17' if kx == 2 and d == 5 else 'INC LR5 13' if kx == 3 and d == 5 else 'INC LR5 1' }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} {{ dest }} {% if d in [1,3] %}; INC LR11 1{% elif kx == 3 and d == 5 %}; ADD LR4 LR4 {{ cr.stepc }} ; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L pair_channel{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qt }} {{ cr.split }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.split }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qt }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qt }} {{ cr.split }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.split }} LR13 ; ADD LR11 LR13 LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ qt }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qt }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR3 2 ; BLT.S LR3 {{ cr.interior_end }}.H pair_x ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.output_ends }}.H pair_y ;;
    HALT ;;
