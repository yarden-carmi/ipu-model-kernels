    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR15 CR0 ;;
pixel:
    SET LR7 LR6 ; SET LR8 CR0 ; SET LR9 LR4 ;;
    DEC LR9 1 ; SET LR10 LR4 ;;
    INC LR10 1 ;;
channel:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 LR7 ; SET LR12 LR7 ;;
    DEC LR11 1 ; INC LR12 1 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR8 {{ cr.one }}.L ;;
{% for dy,dx in [(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)] %}
{% if dy == -1 %}    BEQ LR5 LR0 skip_{{ loop.index }} ;;
{% elif dy == 1 %}    BGE.S LR5 {{ cr.last_y }} skip_{{ loop.index }} ;;
{% endif %}
{% if dx == -1 %}    BEQ LR4 LR0 skip_{{ loop.index }} ;;
{% elif dx == 1 %}    BGE.S LR4 {{ cr.last_x }} skip_{{ loop.index }} ;;
{% endif %}
    LD.MULT R0 {{ 'LR11' if dy < 0 else 'LR12' if dy > 0 else 'LR7' }} {{ cr.in0 }} ;;
    MULT.EE {{ 'LR9' if dx < 0 else 'LR10' if dx > 0 else 'LR4' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR8 {{ cr.one }}.L ;;
skip_{{ loop.index }}:
{% endfor %}
    ADD LR7 LR7 {{ cr.in0_d2 }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.in0_d1 }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    INC LR15 1 ; INC LR4 2 ;;
    BGE.S LR15 {{ cr.rows }} done ;;
    BLT.S LR4 {{ cr.width }} pixel ;;
    SET LR4 CR0 ; INC LR5 2 ; INC LR6 2 ; BEQ LR0 LR0 pixel ;;
done:
    HALT ;;
