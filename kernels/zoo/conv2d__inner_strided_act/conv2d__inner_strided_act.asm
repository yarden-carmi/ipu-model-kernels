{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro taps(tile, ky) %}
    # For boundary rows, prepare the address and weight alongside the bounds check.
    {{'SUB LR4 LR3 CR1' if ky == 0 else ('ADD LR4 LR3 CR1' if ky == 2 else 'SET LR4 LR3')}} ; SET LR7 CR0 ; {% if ky != 0 %}SET LR8 LR11 ;{% endif %} ;;
    {% if ky == 0 %}ADD LR1 LR4 LR4 ; LD.MULT R0 LR5 {{cr.weights}} ; BLT.S LR4 CR0 skip_{{tile}}_{{ky}} ;;{% endif %}
    {% if ky == 2 %}ADD LR1 LR4 LR4 ; LD.MULT R0 LR5 {{cr.weights}} ; BGE.S LR4 {{cr.scan_height}} skip_{{tile}}_{{ky}} ;;{% endif %}
    {% if ky == 1 %}ADD LR1 LR4 LR4 ; LD.MULT R0 LR5 {{cr.weights}} ;;{% endif %}
    ADD LR4 LR1 CR1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.in0}} LR11 ;;
    MULT.RC.VE {{'LR9' if tile == 0 else 'LR12'}} LR7 0 {{'LR10' if tile == 0 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD ; LD.MULT R1 LR5 {{cr.weights}} ;;
    MULT.RC.VE {{'LR9' if tile == 0 else 'LR12'}} LR8 0 {{'LR10' if tile == 0 else 'LR0'}} {{full}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR5 1 ;;
    MULT.RC.VE {{'LR0' if tile == 0 else 'LR11'}} LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR8 1 ;;
    MULT.RC.VE {{'LR0' if tile == 0 else 'LR11'}} LR8 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE {{'LR10' if tile == 0 else 'LR13'}} LR7 {{0 if tile == 0 else 3}} LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR8 1 ;;
    MULT.RC.VE {{'LR10' if tile == 0 else 'LR13'}} LR8 {{0 if tile == 0 else 3}} LR0 {{full}} {{qi}} ; ACC.ADD {% if ky != 1 %}; B end_{{tile}}_{{ky}}{% endif %} ;;
{% if ky != 1 %}
skip_{{tile}}_{{ky}}:
    INC LR5 2 ;;
end_{{tile}}_{{ky}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR1 ; SET LR11 CR0 ;;
    DEC LR9 1 ; INC LR11 128 ; DEC LR2 1 ;;
    SET LR12 LR11 ; SET LR13 LR11 ; SET LR14 CR0 ;;
    DEC LR12 1 ; INC LR13 1 ; INC LR14 {{cout}} ; LD.MASK LR10 {{cr.masks}} ;;
channel:
    SET LR3 CR0 ;;
row:
{% for tile in range(2) %}
    LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{cr.weights}} ; INC LR5 1 ;;
    MULT.EE LR11 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR5 1 ; SET LR8 LR11 ;;
{% for ky in range(3) %}{{taps(tile,ky)}}{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.scan_tail ~ '.L' if tile else full}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; DEC LR5 8 {% if tile == 1 %}; INC LR3 1 ; BLT.S LR3 {{cr.scan_end}} row{% endif %} ;;
{% endfor %}
    INC LR5 8 ; DEC LR14 1 ;;
    BLT.S CR0 LR14 channel ;;
    HALT ;;
