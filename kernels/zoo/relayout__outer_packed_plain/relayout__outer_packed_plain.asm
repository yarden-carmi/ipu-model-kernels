    DEC LR2 1 ; SET LR9 CR0 ;;
    INC LR9 2 ;;
channel:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR5 LR4 ;;
    DEC LR7 1 ; INC.MODP2 LR5 {{cr.odd_index}} 7 ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% for group in range(2) %}
{% for y in range(9 if group == 0 else 5) %}
{% for x in range(7) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; ADD LR6 LR6 LR8 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; ADD LR6 LR6 LR9 {% if not (group == 1 and y == 4 and x == 6) %}; LD.MULT R0 LR6 {{cr.in0}}{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.normal_tail if group == 0 else cr.final_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 {% if group == 0 %}; SET LR7 CR0{% else %}; INC LR4 1{% endif %} ;;
{% if group == 0 %}
    DEC LR7 1 ;;
{% endif %}
{% endfor %}
    BNE LR4 {{cr.eight}} next ;;
    INC LR8 1 ; DEC LR9 1 ;;
next:
    BLT.S LR4 {{cr.limit}} channel ;;
    HALT ;;
