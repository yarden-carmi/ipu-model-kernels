{# One output row: the gate row in R_ACC -> out row LR2 (constant rows at LR8, two per row). #}
{% macro row(ds) %}
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ; LD.MULT R0 LR0 {{ cr.step }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.SUB ; LD.MULT R0 LR8 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_a }}.L {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.step }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; DEC LR8 2 ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ;;
{% endmacro %}

{# All channel chunks of one output position whose gate is zero (a border position): R_ACC = 0, then the row. #}
{% macro zero_chunks(tag) %}
    SET LR5 CR0 ;;
zk_{{ tag }}:
    BNE LR5 {{ cr.chunks }}.L zf_{{ tag }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ;;
    {{ row(cr.pair ~ '.L') }}
    B zd_{{ tag }} ;;
zf_{{ tag }}:
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_a }}.L ; ACC.ADD.FIRST ;;
    {{ row(cr.full ~ '.L') }}
zd_{{ tag }}:
    INC LR5 1 ; BNE LR5 {{ cr.chunks }}.L zk_{{ tag }} ;;
{% endmacro %}

{# All channel chunks of one interior position (h, w): lane l of chunk k is channel 128k + l, element
   LR6 (w mod 128) of the in0 row at LR1, one row a channel (3 words a lane). #}
{% macro gather_chunks(tag) %}
    SET LR5 CR0 ;;
gk_{{ tag }}:
    BNE LR5 {{ cr.chunks }}.L gf_{{ tag }} ;;
gl_{{ tag }}:
    SET LR4 CR0 ;;
gl1_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.pair }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.pair }}.H ; ADD LR1 LR1 LR14 ;;
    INC LR4 1 ; BNE LR4 {{ cr.lanes }}.L gl1_{{ tag }} ;;
    {{ row(cr.pair ~ '.L') }}
    B gd_{{ tag }} ;;
gf_{{ tag }}:
    SET LR4 CR0 ;;
gf1_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR6 {{ cr.gain }} 0 LR0 {{ cr.pair }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.pair }}.H ; ADD LR1 LR1 LR14 ;;
    INC LR4 1 ; BNE LR4 {{ cr.lanes }}.H gf1_{{ tag }} ;;
    {{ row(cr.full ~ '.L') }}
gd_{{ tag }}:
    INC LR5 1 ; BNE LR5 {{ cr.chunks }}.L gk_{{ tag }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
batch:
    ADD LR3 LR9 CR0 ; SET LR7 CR0 ;;
hloop:
    BEQ LR7 CR0 hbord ;;
    BEQ LR7 {{ cr.hlast }} hbord ;;
    {# interior row h = h' - 1: w' = 0 border, w' = 1..W gathered, w' = W + 1 border #}
    {{ zero_chunks('i0') }}
    SET LR11 CR1 ; SET LR6 CR0 ; SET LR10 CR0 ;;
wloop:
    ADD LR1 LR3 LR10 ;;
    {{ gather_chunks('wi') }}
    INC LR6 1 ; BNE LR6 {{ cr.lanes }}.H wnw ;;
    SET LR6 CR0 ; INC LR10 1 ;;
wnw:
    INC LR11 1 ; BNE LR11 LR12 wloop ;;
    {{ zero_chunks('i1') }}
    ADD LR3 LR3 {{ cr.chunks }}.H ; B hnext ;;
hbord:
    {{ zero_chunks('b0') }}
    SET LR11 CR1 ;;
bloop:
    {{ zero_chunks('bw') }}
    INC LR11 1 ; BNE LR11 LR12 bloop ;;
    {{ zero_chunks('b1') }}
hnext:
    INC LR7 1 ; BNE LR7 {{ cr.hlast }} hloop ;;
    ADD LR9 LR9 LR15 ;;
    BNE LR9 LR13 batch ;;
    HALT ;;
