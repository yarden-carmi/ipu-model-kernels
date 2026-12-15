{# A's view interleaves heads in rows; B's columns are stored as rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
{% for h in range(in0_d1) %}
    SET LR3 LR0 ; SET LR4 {{ cr.km }}.H ;;
    INC LR3 {{ h * ((in0_d3 + 127)//128) }} ;;
row{{h}}:
    SET LR6 LR1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR6 {{ ((4+h)*k)//128 }} ; SET LR9 CR0 ;;
    INC LR9 {{ ((4+h)*k)%128 }} ;;
{% if k <= 128 %}
    LD.MULT R0 LR3 {{cr.in0}} ;;
{% endif %}
column{{h}}:
{% for c in range((k+127)//128) %}
{% if k <= 128 %}
    SET LR8 LR6 ;;
{% else %}
    SET LR5 LR3 ; SET LR8 LR6 ;;
    INC LR5 {{c}} ; INC LR8 {{c}} ; LD.MULT R0 LR5 {{cr.in0}} ;;
{% endif %}
    LD.MULT.CYCLIC LR8 {{cr.in1}} LR14 ;;
    LD.MULT.CYCLIC LR8 {{cr.bnext}} LR15 ;;
    MULT.RC.VV LR9 R0 0 LR14 {{cr.width}}.L {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if c == 0 else ''}} LR11 {{cr.dotwidth}}.{{'H' if c == (k+127)//128-1 else 'L'}} ;;
{% endfor %}
    ADD LR6 LR6 {{cr.bstep}} ; INC LR11 1 ; INC LR12 1 ;;
    BLT.S LR12 {{cr.ngroup}}.L column{{h}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; ADD LR3 LR3 {{cr.astep}} ; DEC LR4 1 ;;
    INC LR2 1 ; BNE LR4 CR0 row{{h}} ;;
{% endfor %}
    ADD LR0 LR0 {{cr.agroup}} ; ADD LR1 LR1 {{cr.bgroup}} ; INC LR10 1 ;;
    BLT.S LR10 {{cr.ngroup}}.H group ;;
    HALT ;;
