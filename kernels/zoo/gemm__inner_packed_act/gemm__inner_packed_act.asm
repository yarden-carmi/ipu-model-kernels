{# Walk packed spatial rows in place. Each product is reduced into the
   corresponding output lane, allowing the input and output packs to differ. #}
{% set w = in0_d3 %}
{% set h = in0_d2 %}
{% set run = (2*w + 127)//128 %}
{% macro row(r, tag) %}
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR11 LR2 ;;
    INC LR11 {{ (r//2)*run + ((r%2)*w)//128 }} ; INC LR6 {{ ((r%2)*w)%128 }} ;;
{{tag}}_pixel:
    SET LR9 LR4 ; SET LR10 CR0 ; SET LR12 LR11 ;;
    DEC LR9 1 ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ;;
{{tag}}_channel:
    LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; {% if true %}AGG.SUM{% endif %} LR7 {{cr.one}}.L ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; ADD LR12 LR12 {{cr.pitch}} ; INC LR10 1 ;;
    BLT.S LR10 {{cr.k}} {{tag}}_channel ;;
    LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; LD.MULT.CYCLIC LR9 {{cr.coeff}} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR6 {{cr.lanes}} {{tag}}_input_ok ;;
    SET LR6 CR0 ; INC LR11 1 ;;
{{tag}}_input_ok:
    BLT.S LR7 {{cr.lanes}} {{tag}}_output_ok ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; SET LR7 CR0 ;;
{{tag}}_output_ok:
    BLT.S LR8 LR14 {{tag}}_pixel ;;
{% endmacro %}
{% macro group(count, tag) %}
    SET LR7 CR0 ;;
    {% for r in range(count) %}{{ row(r, tag ~ '_' ~ r) }}{% endfor %}
    {% if (count*w)%128 %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail if count == 4 else cr.lasttail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{w}} ; DEC LR3 1 ;;
channel:
    SET LR2 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{h//4}} ;;
    {% if h//4 %}
group_loop:
    {{ group(4, 'full') }}
    INC LR2 {{2*run}} ; DEC LR15 1 ;;
    BGT.S LR15 CR0 group_loop ;;
    {% endif %}
    {% if h%4 %}{{ group(h%4, 'last') }}{% endif %}
    ADD LR4 LR4 {{cr.coeffstep}} ; INC LR5 1 ;;
    BLT.S LR5 {{cr.n}} channel ;;
    HALT ;;
